import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/sync/sync_config.dart';
import 'package:masiro/data/sync/sync_crypto.dart';
import 'package:masiro/data/sync/sync_events.dart';
import 'package:masiro/data/sync/sync_failure.dart';
import 'package:masiro/data/sync/sync_file.dart';
import 'package:masiro/data/sync/sync_local_store.dart';
import 'package:masiro/data/sync/sync_message_card.dart';
import 'package:masiro/data/sync/sync_snapshot.dart';
import 'package:masiro/data/sync/sync_task.dart';
import 'package:masiro/data/sync/sync_types.dart';
import 'package:masiro/data/sync/webdav_client.dart';
import 'package:masiro/di/get_it.dart';

/// 首页/收藏页同步按钮上显示的状态。
enum SyncIndicator { unconfigured, synced, pending, syncing, error }

/// 全应用共用：读取本机配置，执行 WebDAV 同步，维护状态和任务。
class SyncService extends ChangeNotifier {
  SyncService._();

  static final SyncService instance = SyncService._();

  static const Duration realtimeDebounce = Duration(seconds: 15);
  static const Duration realtimeMaxPending = Duration(seconds: 30);
  static const Duration dataSaverMaxPending = Duration(minutes: 30);

  final SyncConfigStore _configStore = const SyncConfigStore();
  final SyncLocalStore _localStore = SyncLocalStore();
  final SyncSnapshotService _snapshotService = SyncSnapshotService();
  final SyncMessageCard _messageCard = SyncMessageCard();
  final StreamController<SyncFailure> _failureController =
      StreamController<SyncFailure>.broadcast(sync: true);

  SyncConfig _config = const SyncConfig();
  SyncState _state = const SyncState();
  bool _initialized = false;
  Future<void>? _initializing;
  bool _isSyncing = false;
  bool _queuedManualSync = false;
  bool _isApplyingRemote = false;
  bool _cancelRequested = false;
  WebDavClient? _activeClient;
  int? _activeTaskId;
  String? _activeUploadFile;
  int _changeEpoch = 0;
  int _nextTaskId = 0;
  Timer? _debounceTimer;
  Timer? _maxPendingTimer;
  Timer? _dataSaverTimer;
  StreamSubscription<SyncCategory>? _eventsSubscription;
  Future<void> _stateWrite = Future<void>.value();
  Future<void> _logWrite = Future<void>.value();
  final List<SyncTask> _tasks = <SyncTask>[];

  SyncConfig get config => _config;

  SyncState get state => _state;

  bool get isSyncing => _isSyncing;

  List<SyncTask> get tasks => List<SyncTask>.unmodifiable(_tasks);

  SyncTask? get activeTask {
    for (final task in _tasks) {
      if (task.isRunning) {
        return task;
      }
    }
    return null;
  }

  Stream<SyncFailure> get failures => _failureController.stream;

  SyncIndicator get indicator {
    if (!_config.isConfigured) {
      return SyncIndicator.unconfigured;
    }
    if (_isSyncing) {
      return SyncIndicator.syncing;
    }
    if (_state.lastError != null) {
      return SyncIndicator.error;
    }
    if (_state.pendingChanges) {
      return SyncIndicator.pending;
    }
    return SyncIndicator.synced;
  }

  Future<void> initialize() {
    final existing = _initializing;
    if (existing != null) {
      return existing;
    }
    final future = _initialize();
    _initializing = future;
    return future;
  }

  Future<void> _initialize() async {
    _config = await _configStore.load();
    _state = await _localStore.loadState();
    if (_state.deviceId.isEmpty) {
      _state = _state.copyWith(deviceId: _newDeviceId());
      await _persistState();
    }
    final lastLocalChangeAt = _state.lastLocalChangeAt;
    final lastSyncAt = _state.lastSyncAt;
    if (!_state.pendingChanges &&
        lastLocalChangeAt != null &&
        (lastSyncAt == null || lastLocalChangeAt.isAfter(lastSyncAt))) {
      _state = _state.copyWith(pendingChanges: true);
      await _persistState();
    }
    if (_state.lastError != null &&
        syncFailureKindFromName(_state.lastError) == null) {
      _state = _state.copyWith(lastError: SyncFailureKind.unknown.name);
      await _persistState();
    }
    _eventsSubscription ??= SyncEvents.instance.changes.listen(_onDataChanged);
    _initialized = true;
    notifyListeners();
  }

  /// App 启动完成后的第一个同步节点。VeneraX 的行为是启动时检查远端。
  Future<void> onAppStarted() async {
    await initialize();
    if (!_config.autoSyncEnabled) {
      return;
    }
    await syncNow(trigger: 'startup');
  }

  Future<void> onAppResumed() async {
    await initialize();
    if (!_config.autoSyncEnabled) {
      return;
    }
    // 回到前台只在本机有 pending 时结算；结算上传时若发现本机落后远端，
    // 按 VeneraX 的落后保护转为下载远端新版本，避免旧快照覆盖云端。
    if (_state.pendingChanges) {
      unawaited(syncNow(trigger: 'resume'));
    }
  }

  Future<void> onAppPaused() async {
    await initialize();
    if (!_config.autoSyncEnabled || !_state.pendingChanges) {
      return;
    }
    _cancelUploadTimers();
    unawaited(syncNow(trigger: 'pause'));
  }

  Future<SyncFailure?> testConnection(SyncConfig config) async {
    try {
      final client = WebDavClient(
        url: config.url,
        username: config.username,
        password: config.password,
      );
      await client.testConnection();
      await _log(
        state: 'tested',
        action: 'config',
        trigger: 'config',
        direction: 'check',
        mode: config.mode,
      );
      return null;
    } catch (error) {
      final failure = _mapFailure(error);
      await _log(
        state: 'tested',
        action: 'config',
        trigger: 'config',
        direction: 'check',
        success: false,
        mode: config.mode,
        errorKind: failure.kind,
      );
      return failure;
    }
  }

  Future<void> saveConfig(SyncConfig next) async {
    await initialize();
    final previous = _config;
    await _configStore.save(next);
    _config = next;
    if (!next.autoSyncEnabled) {
      _cancelUploadTimers();
    } else if (_state.pendingChanges) {
      _schedulePendingUpload();
    }
    if (previous.url.trim() != next.url.trim() ||
        previous.syncPassword != next.syncPassword) {
      _state = _state.copyWith(lastError: null);
      await _persistState();
    }
    if (next.isConfigured) {
      await _log(
        state: 'configured',
        action: 'config',
        trigger: 'config',
        direction: 'check',
        mode: next.mode,
      );
    }
    notifyListeners();
  }

  Future<void> reloadConfig() async {
    await initialize();
    _config = await _configStore.load();
    if (!_config.autoSyncEnabled) {
      _cancelUploadTimers();
    } else if (_state.pendingChanges) {
      _schedulePendingUpload();
    }
    notifyListeners();
  }

  /// 手动备份导入完成后调用：读取备份里恢复的 WebDAV 配置。
  /// 自动同步已开启时强制把导入的数据上传；仅手动模式只标记待同步。
  Future<void> afterManualBackupImported() async {
    await initialize();
    _config = await _configStore.load();
    if (!_config.isConfigured) {
      notifyListeners();
      return;
    }
    if (_config.autoSyncEnabled) {
      await forceUpload(trigger: 'import');
      return;
    }
    _markPending();
    notifyListeners();
  }

  Future<List<RemoteSyncFile>> listRemoteSnapshots() async {
    await initialize();
    final client = _client(track: false);
    final files = await _listRemote(client);
    files.sort(_compareNewestFirst);
    return files;
  }

  Future<List<SyncLogEntry>> loadLogs() async {
    await _logWrite;
    return _localStore.loadLogs();
  }

  Future<void> clearLogs() async {
    final next = _logWrite.then((_) async {
      try {
        await _localStore.clearLogs();
      } catch (_) {
        _warn('clear sync logs failed');
      }
    });
    _logWrite = next;
    await next;
    notifyListeners();
  }

  Future<void> _appendLog(SyncLogEntry entry) {
    final next = _logWrite.then((_) async {
      try {
        await _localStore.addLog(entry);
      } catch (_) {
        _warn('save sync log failed');
      }
    });
    _logWrite = next;
    return next;
  }

  Future<void> _log({
    required String state,
    required String action,
    required String trigger,
    required String direction,
    bool success = true,
    String? fileName,
    int? version,
    String? platform,
    int? bytes,
    int? durationMs,
    int? remoteCount,
    int? itemCount,
    int? localVersion,
    int? remoteVersion,
    WebDavSyncMode? mode,
    SyncCategory? category,
    SyncFailureKind? errorKind,
  }) {
    final entry = SyncLogEntry(
      time: DateTime.now(),
      state: state,
      action: action,
      trigger: trigger,
      direction: direction,
      success: success,
      fileName: fileName,
      version: version,
      platform: platform,
      bytes: bytes,
      durationMs: durationMs,
      remoteCount: remoteCount,
      itemCount: itemCount,
      localVersion: localVersion,
      remoteVersion: remoteVersion,
      mode: mode?.name,
      category: category?.name,
      errorKind: errorKind?.name,
    );
    _writeAppLog(entry);
    return _appendLog(entry);
  }

  /// 同时写入可导出的普通应用日志（设置 → 日志）。
  ///
  /// 同步日志页只作为用户基础检查；排查和问题反馈依赖普通日志。这里只写
  /// 结构化的安全字段，不写地址、用户名、密码、同步密码、Cookie 或账号列表。
  void _writeAppLog(SyncLogEntry entry) {
    if (!getIt.isRegistered<Logger>()) {
      return;
    }
    try {
      final parts = <String>[
        'state=${entry.state}',
        'action=${entry.action}',
        'trigger=${entry.trigger}',
        'direction=${entry.direction}',
        'success=${entry.success}',
        if (entry.mode != null) 'mode=${entry.mode}',
        if (entry.category != null) 'category=${entry.category}',
        if (entry.remoteCount != null) 'remoteCount=${entry.remoteCount}',
        if (entry.itemCount != null) 'itemCount=${entry.itemCount}',
        if (entry.localVersion != null) 'localVersion=${entry.localVersion}',
        if (entry.remoteVersion != null) 'remoteVersion=${entry.remoteVersion}',
        if (entry.fileName != null) 'file=${entry.fileName}',
        if (entry.version != null) 'fileVersion=${entry.version}',
        if (entry.platform != null) 'platform=${entry.platform}',
        if (entry.bytes != null) 'bytes=${entry.bytes}',
        if (entry.durationMs != null) 'durationMs=${entry.durationMs}',
        if (entry.errorKind != null) 'errorKind=${entry.errorKind}',
      ];
      final message = '[WebDAV] ${parts.join(' ')}';
      final logger = getIt<Logger>();
      if (entry.success) {
        logger.i(message);
      } else {
        logger.w(message);
      }
    } catch (_) {
      // 普通日志写入失败不能中断同步。
    }
  }

  void _beginTask(SyncTask task) {
    _cancelRequested = false;
    _activeClient = null;
    _activeUploadFile = null;
    _activeTaskId = task.id;
  }

  void _endTask() {
    _cancelRequested = false;
    _activeClient = null;
    _activeUploadFile = null;
    _activeTaskId = null;
  }

  Future<void> syncNow({
    String trigger = 'manual',
  }) async {
    await initialize();
    if (!_config.isConfigured) {
      return;
    }
    if (_isSyncing) {
      // 用户在同步中再次点“立即同步”时，排队一次，避免静默丢弃。
      if (trigger == 'manual') {
        _queuedManualSync = true;
      }
      return;
    }
    _isSyncing = true;
    final task = _startTask(SyncTaskAction.sync, trigger);
    _beginTask(task);
    final started = DateTime.now();
    await _log(
      state: 'started',
      action: SyncTaskAction.sync.wireName,
      trigger: trigger,
      direction: 'check',
      localVersion: _state.version,
      mode: _config.mode,
    );
    await _messageCard.start();
    try {
      final client = _client();
      _updateTask(task.id, phase: 'checking');
      await _log(
        state: 'checking',
        action: SyncTaskAction.sync.wireName,
        trigger: trigger,
        direction: 'check',
        localVersion: _state.version,
        mode: _config.mode,
      );
      final remoteFiles = await _listRemote(client);
      await _logRemoteList(
        files: remoteFiles,
        action: SyncTaskAction.sync.wireName,
        trigger: trigger,
      );
      await _adoptPendingPublish(remoteFiles);
      final remoteMax = SyncFileNames.maxVersion(remoteFiles);
      switch (decideSyncDirection(
        pendingChanges: _state.pendingChanges,
        remoteEmpty: remoteFiles.isEmpty,
        localVersion: _state.version,
        remoteMaxVersion: remoteMax,
      )) {
        case SyncDirection.download:
          await _downloadLatest(client, remoteFiles, task, trigger);
        case SyncDirection.upload:
          _updateTask(task.id, action: SyncTaskAction.upload);
          await _upload(
            client,
            remoteFiles,
            task,
            trigger,
          );
        case SyncDirection.noop:
          await _recordNoop(task, trigger, started, remoteFiles);
      }
    } catch (error) {
      if (_isCancellation(error)) {
        await _recordCanceled(task, trigger, started);
      } else {
        await _recordFailure(error, task, trigger, started);
      }
    } finally {
      _isSyncing = false;
      _finishedTask(task);
      _endTask();
      await _messageCard.stop();
      notifyListeners();
      if (_queuedManualSync) {
        _queuedManualSync = false;
        unawaited(syncNow(trigger: 'manual'));
      }
    }
  }

  Future<void> forceUpload({String trigger = 'force'}) async {
    await initialize();
    if (!_config.isConfigured || _isSyncing) {
      return;
    }
    _isSyncing = true;
    final task = _startTask(SyncTaskAction.forceUpload, trigger);
    _beginTask(task);
    final started = DateTime.now();
    await _log(
      state: 'started',
      action: SyncTaskAction.forceUpload.wireName,
      trigger: trigger,
      direction: 'upload',
      localVersion: _state.version,
      mode: _config.mode,
    );
    await _messageCard.start();
    try {
      final client = _client();
      _updateTask(task.id, phase: 'checking');
      await _log(
        state: 'checking',
        action: SyncTaskAction.forceUpload.wireName,
        trigger: trigger,
        direction: 'upload',
        localVersion: _state.version,
        mode: _config.mode,
      );
      final remoteFiles = await _listRemote(client);
      await _logRemoteList(
        files: remoteFiles,
        action: SyncTaskAction.forceUpload.wireName,
        trigger: trigger,
      );
      await _upload(client, remoteFiles, task, trigger);
    } catch (error) {
      if (_isCancellation(error)) {
        await _recordCanceled(task, trigger, started);
      } else {
        await _recordFailure(error, task, trigger, started);
      }
    } finally {
      _isSyncing = false;
      _finishedTask(task);
      _endTask();
      await _messageCard.stop();
      notifyListeners();
    }
  }

  Future<void> restoreRemote(
    RemoteSyncFile file, {
    String trigger = 'restore',
  }) async {
    await initialize();
    if (!_config.isConfigured || _isSyncing) {
      return;
    }
    _isSyncing = true;
    final task = _startTask(SyncTaskAction.restore, trigger);
    _beginTask(task);
    final started = DateTime.now();
    await _log(
      state: 'started',
      action: SyncTaskAction.restore.wireName,
      trigger: trigger,
      direction: 'download',
      fileName: file.fileName,
      version: file.version,
      platform: file.platform.wireName,
      localVersion: _state.version,
      remoteVersion: file.version,
      mode: _config.mode,
    );
    await _messageCard.start();
    try {
      final client = _client();
      await _downloadFile(client, file, task, trigger);
    } catch (error) {
      if (_isCancellation(error)) {
        await _recordCanceled(task, trigger, started);
      } else {
        await _recordFailure(error, task, trigger, started);
      }
    } finally {
      _isSyncing = false;
      _finishedTask(task);
      _endTask();
      await _messageCard.stop();
      notifyListeners();
    }
  }

  WebDavClient _client({bool track = true}) {
    final client = WebDavClient(
      url: _config.url,
      username: _config.username,
      password: _config.password,
    );
    if (track) {
      _activeClient = client;
      if (_cancelRequested) {
        client.cancel();
      }
    }
    return client;
  }

  /// 取消当前正在执行的 WebDAV 任务；网络、发布 latest 与本地应用都可取消。
  void cancelCurrent() {
    if (!_isSyncing || _activeTaskId == null) {
      return;
    }
    final current = _currentTask(_activeTaskId!);
    if (!current.isRunning || !current.cancelable) {
      return;
    }
    _cancelRequested = true;
    _activeClient?.cancel();
    _updateTask(
      current.id,
      phase: 'canceling',
      cancelable: false,
    );
    notifyListeners();
  }

  bool _isCancellation(Object error) {
    return _cancelRequested ||
        error is SyncCanceledException ||
        (error is WebDavException && error.kind == WebDavFailureKind.canceled);
  }

  void _throwIfCanceled() {
    if (_cancelRequested) {
      throw const SyncCanceledException();
    }
  }

  Future<void> _cleanupCanceledUpload() async {
    final fileName = _activeUploadFile;
    final uploadClient = _activeClient;
    _activeUploadFile = null;
    if (fileName == null || uploadClient == null) {
      return;
    }
    final cleanup = _client(track: false);
    try {
      await cleanup.delete(fileName);
      _warn('canceled upload cleanup deleted $fileName');
    } catch (error) {
      final failure = _mapFailure(error);
      _warn('canceled upload cleanup failed: ${failure.kind.name}');
    }
  }

  Future<List<RemoteSyncFile>> _listRemote(WebDavClient client) async {
    final rawFiles = await client.listFiles();
    final files = <RemoteSyncFile>[];
    for (final raw in rawFiles) {
      final parsed = SyncFileNames.parse(raw.name, size: raw.size);
      if (parsed != null) {
        files.add(parsed);
      }
    }
    return files;
  }

  Future<void> _logRemoteList({
    required List<RemoteSyncFile> files,
    required String action,
    required String trigger,
  }) async {
    final remoteMax = SyncFileNames.maxVersion(files);
    await _log(
      state: files.isEmpty ? 'remoteEmpty' : 'remoteListed',
      action: action,
      trigger: trigger,
      direction: 'check',
      remoteCount: files.length,
      remoteVersion: remoteMax == 0 ? null : remoteMax,
      localVersion: _state.version,
      mode: _config.mode,
    );
  }

  Future<bool> _adoptPendingPublish(List<RemoteSyncFile> files) async {
    final pendingName = _state.pendingPublishFileName;
    if (pendingName == null) {
      return false;
    }
    RemoteSyncFile? pendingFile;
    for (final file in files) {
      if (file.fileName == pendingName) {
        pendingFile = file;
        break;
      }
    }
    final pendingSize = _state.pendingPublishSize;
    final sizeMatches = pendingFile != null &&
        (pendingSize == null ||
            pendingFile.size == null ||
            pendingSize == pendingFile.size);
    if (pendingFile == null || !sizeMatches) {
      // 同名文件不存在，或大小对不上（例如上传被截断）：不能把它当成
      // 本机已经成功发布，清掉过期的发布会话，按正常方向继续。
      _state = _state.copyWith(
        pendingPublishFileName: null,
        pendingPublishVersion: null,
        pendingPublishSize: null,
      );
      await _persistState();
      return false;
    }
    final now = DateTime.now();
    _state = _state.copyWith(
      version: pendingFile.version,
      pendingChanges: false,
      pendingPublishFileName: null,
      pendingPublishVersion: null,
      pendingPublishSize: null,
      lastSyncAt: now,
      lastError: null,
    );
    await _persistState();
    await _log(
      state: 'recovered',
      action: 'sync',
      trigger: 'recovery',
      direction: 'upload',
      fileName: pendingName,
      version: pendingFile.version,
      platform: pendingFile.platform.wireName,
      localVersion: pendingFile.version,
      remoteVersion: pendingFile.version,
      mode: _config.mode,
    );
    notifyListeners();
    return true;
  }

  Future<void> _downloadLatest(
    WebDavClient client,
    List<RemoteSyncFile> files,
    SyncTask task,
    String trigger,
  ) async {
    final latest = List<RemoteSyncFile>.of(files)..sort(_compareNewestFirst);
    await _downloadFile(client, latest.first, task, trigger);
  }

  Future<void> _downloadFile(
    WebDavClient client,
    RemoteSyncFile file,
    SyncTask task,
    String trigger,
  ) async {
    final restore = task.action == SyncTaskAction.restore;
    final taskAction =
        restore ? SyncTaskAction.restore : SyncTaskAction.download;
    final logAction = taskAction.wireName;
    final started = DateTime.now();
    await _messageCard.start();
    await _messageCard.updateDirection('download');
    _updateTask(
      task.id,
      action: taskAction,
      phase: 'downloading',
      fileName: file.fileName,
      bytes: file.size,
    );
    await _log(
      state: 'downloading',
      action: logAction,
      trigger: trigger,
      direction: 'download',
      fileName: file.fileName,
      version: file.version,
      platform: file.platform.wireName,
      bytes: file.size,
      localVersion: _state.version,
      remoteVersion: file.version,
      mode: _config.mode,
    );
    final bytes = await client.download(file.fileName);
    await _log(
      state: 'downloaded',
      action: logAction,
      trigger: trigger,
      direction: 'download',
      fileName: file.fileName,
      version: file.version,
      platform: file.platform.wireName,
      bytes: bytes.length,
      durationMs: DateTime.now().difference(started).inMilliseconds,
      localVersion: _state.version,
      remoteVersion: file.version,
      mode: _config.mode,
    );
    _throwIfCanceled();
    _updateTask(task.id, phase: 'applying', progress: 0.6);
    final decodeStarted = DateTime.now();
    final syncPassword = _config.syncPassword;
    final snapshot = await _decodeSnapshot(bytes, syncPassword);
    await _hydrateLegacySyncAssets(client, snapshot);
    await _log(
      state: 'applying',
      action: logAction,
      trigger: trigger,
      direction: 'download',
      fileName: file.fileName,
      version: file.version,
      platform: file.platform.wireName,
      bytes: bytes.length,
      durationMs: DateTime.now().difference(decodeStarted).inMilliseconds,
      localVersion: _state.version,
      remoteVersion: file.version,
      mode: _config.mode,
    );
    _throwIfCanceled();
    final applyStarted = DateTime.now();
    _isApplyingRemote = true;
    try {
      await _snapshotService.apply(
        snapshot,
        enabledCategories: _config.enabledCategories,
        restoreLoginCookies: _config.restoreLoginCookies,
        isCancelled: () => _cancelRequested,
      );
    } finally {
      _isApplyingRemote = false;
    }
    _throwIfCanceled();
    SyncEvents.instance.appDataApplied();
    await _log(
      state: 'applied',
      action: logAction,
      trigger: trigger,
      direction: 'download',
      fileName: file.fileName,
      version: file.version,
      platform: file.platform.wireName,
      bytes: bytes.length,
      durationMs: DateTime.now().difference(applyStarted).inMilliseconds,
      localVersion: file.version,
      remoteVersion: file.version,
      mode: _config.mode,
    );
    final now = DateTime.now();
    _state = _state.copyWith(
      version: file.version,
      pendingChanges: false,
      pendingPublishFileName: null,
      pendingPublishVersion: null,
      pendingPublishSize: null,
      lastSyncAt: now,
      lastError: null,
    );
    await _persistState();
    _updateTask(task.id, phase: 'completed', progress: 1);
    await _log(
      state: 'completed',
      action: logAction,
      trigger: trigger,
      direction: 'download',
      fileName: file.fileName,
      version: file.version,
      platform: file.platform.wireName,
      bytes: bytes.length,
      durationMs: now.difference(started).inMilliseconds,
      localVersion: file.version,
      remoteVersion: file.version,
      mode: _config.mode,
    );
    notifyListeners();
  }

  Future<void> _upload(
    WebDavClient client,
    List<RemoteSyncFile> files,
    SyncTask task,
    String trigger,
  ) async {
    final force = task.action == SyncTaskAction.forceUpload;
    final taskAction =
        force ? SyncTaskAction.forceUpload : SyncTaskAction.upload;
    final logAction = taskAction.wireName;

    // VeneraX 的自动上传保护：上传统一前重新读一次远端。落地方向检查和
    // 实际上传之间如果其他设备上传了更高版本，这里必须转为下载，不能用旧
    // 数据盖成 remoteMax + 1。显式强制上传不走这个保护。
    var uploadFiles = files;
    if (!force) {
      final freshFiles = await _listRemote(client);
      final freshMax = SyncFileNames.maxVersion(freshFiles);
      if (shouldSkipStaleUpload(
        force: false,
        localVersion: _state.version,
        remoteMaxVersion: freshMax,
      )) {
        await _log(
          state: 'staleUpload',
          action: logAction,
          trigger: trigger,
          direction: 'download',
          localVersion: _state.version,
          remoteVersion: freshMax,
          mode: _config.mode,
        );
        await _downloadLatest(client, freshFiles, task, trigger);
        return;
      }
      uploadFiles = freshFiles;
    }

    final remoteMax = SyncFileNames.maxVersion(uploadFiles);
    final version = SyncFileNames.nextVersion(
      localVersion: _state.version,
      remoteMaxVersion: remoteMax,
    );
    final platform = currentSyncPlatform();
    final fileName = SyncFileNames.build(
      version: version,
      platform: platform,
    );
    final epoch = _changeEpoch;
    final started = DateTime.now();
    await _messageCard.start();
    await _messageCard.updateDirection('upload');
    _updateTask(
      task.id,
      action: taskAction,
      phase: 'building',
      progress: 0.2,
    );
    await _log(
      state: 'building',
      action: logAction,
      trigger: trigger,
      direction: 'upload',
      fileName: fileName,
      version: version,
      platform: platform.wireName,
      localVersion: _state.version,
      remoteVersion: remoteMax == 0 ? null : remoteMax,
      mode: _config.mode,
    );
    final buildStarted = DateTime.now();
    final snapshot = await _snapshotService.build(
      config: _config,
      version: version,
      deviceId: _state.deviceId,
      platform: platform,
      includeFileContents: false,
    );
    final syncPassword = _config.syncPassword;
    final bytes = await Isolate.run(
      () => SyncSnapshotCodec.encodeBinaryFromLocalFiles(
        snapshot,
        syncPassword,
      ),
    );
    await _log(
      state: 'snapshotBuilt',
      action: logAction,
      trigger: trigger,
      direction: 'upload',
      fileName: fileName,
      version: version,
      platform: platform.wireName,
      bytes: bytes.length,
      durationMs: DateTime.now().difference(buildStarted).inMilliseconds,
      localVersion: _state.version,
      remoteVersion: remoteMax == 0 ? null : remoteMax,
      mode: _config.mode,
    );
    _throwIfCanceled();
    _updateTask(
      task.id,
      phase: 'uploading',
      progress: 0.5,
      fileName: fileName,
      bytes: bytes.length,
    );
    _state = _state.copyWith(
      pendingPublishFileName: fileName,
      pendingPublishVersion: version,
      pendingPublishSize: bytes.length,
    );
    await _persistState();
    await _log(
      state: 'uploading',
      action: logAction,
      trigger: trigger,
      direction: 'upload',
      fileName: fileName,
      version: version,
      platform: platform.wireName,
      bytes: bytes.length,
      localVersion: _state.version,
      remoteVersion: remoteMax == 0 ? null : remoteMax,
      mode: _config.mode,
    );
    _activeUploadFile = fileName;
    await client.upload(fileName, bytes);
    _activeUploadFile = null;
    _updateTask(
      task.id,
      phase: 'publishing',
      progress: 0.8,
    );
    await _log(
      state: 'uploaded',
      action: logAction,
      trigger: trigger,
      direction: 'upload',
      fileName: fileName,
      version: version,
      platform: platform.wireName,
      bytes: bytes.length,
      durationMs: DateTime.now().difference(started).inMilliseconds,
      localVersion: version,
      remoteVersion: version,
      mode: _config.mode,
    );
    _throwIfCanceled();
    await _log(
      state: 'latestUploading',
      action: logAction,
      trigger: trigger,
      direction: 'upload',
      fileName: SyncFileNames.latestFileName,
      version: version,
      platform: platform.wireName,
      bytes: bytes.length,
      localVersion: version,
      remoteVersion: version,
      mode: _config.mode,
    );
    try {
      // 版本文件已经上传了完整快照，latest 再整份 PUT 一次会把流量和
      // 大文件超时风险翻倍。优先让服务端 COPY；COPY 被拒绝/报错/冲突时
      // 回退为整份上传，不能只记一次 latestUploadFailed 然后留下旧镜像。
      var copied = false;
      try {
        copied = await client.copy(
          fileName,
          SyncFileNames.latestFileName,
        );
      } catch (error) {
        if (_isCancellation(error)) {
          rethrow;
        }
        final failure = _mapFailure(error);
        _warn('copy latest.masiro failed: ${failure.kind.name}');
      }
      if (!copied) {
        _warn('copy latest.masiro returned false; uploading full snapshot');
        await client.upload(SyncFileNames.latestFileName, bytes);
      }
      await _log(
        state: 'latestUploaded',
        action: logAction,
        trigger: trigger,
        direction: 'upload',
        fileName: SyncFileNames.latestFileName,
        version: version,
        platform: platform.wireName,
        bytes: bytes.length,
        localVersion: version,
        remoteVersion: version,
        mode: _config.mode,
      );
    } catch (error) {
      if (_isCancellation(error)) {
        rethrow;
      }
      final failure = _mapFailure(error);
      await _log(
        state: 'latestUploadFailed',
        action: logAction,
        trigger: trigger,
        direction: 'upload',
        success: false,
        fileName: SyncFileNames.latestFileName,
        version: version,
        platform: platform.wireName,
        bytes: bytes.length,
        localVersion: version,
        remoteVersion: version,
        mode: _config.mode,
        errorKind: failure.kind,
      );
      _warn('upload latest.masiro failed: ${failure.kind.name}');
    }
    _throwIfCanceled();
    // 旧版分块传输留下的 asset_*.partNNNN 文件在新版单文件快照上传成功后清理。
    await _cleanupLegacyAssetFiles(client);
    _throwIfCanceled();
    final changedDuring = _changeEpoch != epoch;
    final now = DateTime.now();
    _state = _state.copyWith(
      version: version,
      pendingChanges: changedDuring,
      pendingPublishFileName: null,
      pendingPublishVersion: null,
      pendingPublishSize: null,
      lastSyncAt: now,
      lastError: null,
    );
    await _persistState();
    _updateTask(task.id, phase: 'pruning', progress: 0.9);
    await _prune(client, files, fileName, trigger);
    _updateTask(task.id, phase: 'completed', progress: 1);
    await _log(
      state: 'completed',
      action: logAction,
      trigger: trigger,
      direction: 'upload',
      fileName: fileName,
      version: version,
      platform: platform.wireName,
      bytes: bytes.length,
      durationMs: DateTime.now().difference(started).inMilliseconds,
      localVersion: version,
      remoteVersion: version,
      mode: _config.mode,
    );
    if (changedDuring) {
      _schedulePendingUpload();
    } else {
      _cancelUploadTimers();
    }
    notifyListeners();
  }

  Future<void> _cleanupLegacyAssetFiles(WebDavClient client) async {
    try {
      final remote = await client.listFiles();
      for (final file in remote) {
        if (!file.name.startsWith('asset_') || !file.name.contains('.part')) {
          continue;
        }
        try {
          await client.delete(file.name);
        } catch (_) {
          _warn('delete legacy sync asset failed');
        }
      }
    } catch (_) {
      _warn('list legacy sync assets failed');
    }
  }

  /// 解码放在 isolate 中，但异常在 isolate 内部转成普通结果。
  ///
  /// 这样既不会把原始异常类型/消息在 isolate 边界丢掉，也能区分同步密码、
  /// 快照格式和 isolate 自身失败。isolate 自身失败时主线程直接解码一次兜底。
  Future<Map<String, dynamic>> _decodeSnapshot(
    Uint8List bytes,
    String password,
  ) async {
    try {
      final result = await Isolate.run<Map<String, dynamic>>(() {
        try {
          return <String, dynamic>{
            'ok': true,
            'snapshot': SyncSnapshotCodec.decodeBytes(bytes, password),
          };
        } catch (error) {
          if (error is SyncSnapshotFormatException) {
            return <String, dynamic>{
              'ok': false,
              'kind': 'format',
              'message': error.message,
            };
          }
          return <String, dynamic>{
            'ok': false,
            'kind': 'unknown',
            'message': '${error.runtimeType}: $error',
          };
        }
      });
      if (result['ok'] == true) {
        final value = result['snapshot'];
        if (value is Map) {
          return Map<String, dynamic>.from(value);
        }
        throw const SyncSnapshotFormatException('快照内容无法解析');
      }
      final message = '${result['message'] ?? ''}';
      if (result['kind'] == 'format') {
        throw SyncSnapshotFormatException(message);
      }
      throw _SnapshotIsolateFailure(message);
    } on SyncSnapshotFormatException {
      rethrow;
    } catch (error) {
      final message = error is _SnapshotIsolateFailure
          ? error.message
          : '${error.runtimeType}: $error';
      _warn('snapshot isolate decode failed: $message; retrying on main isolate');
      try {
        return SyncSnapshotCodec.decodeBytes(bytes, password);
      } on SyncSnapshotFormatException {
        rethrow;
      } catch (fallback) {
        throw SyncSnapshotFormatException('快照内容无法解析: $fallback');
      }
    }
  }

  /// 兼容旧版「资源分块」快照：旧版本把字体/纸张拆成了 asset_*.partNNNN。
  /// 这是只读兼容，新的上传始终是单文件内嵌资源，不会再产生这些文件。
  Future<void> _hydrateLegacySyncAssets(
    WebDavClient client,
    Map<String, dynamic> snapshot,
  ) async {
    final files = snapshot['files'];
    if (files is! List) {
      return;
    }
    final password = _config.syncPassword;
    for (final raw in files) {
      if (raw is! Map) {
        continue;
      }
      final item = Map<String, dynamic>.from(raw);
      final hash = '${item['assetHash'] ?? ''}';
      if (hash.isEmpty) {
        continue;
      }
      final key = '${item['key'] ?? ''}';
      final category = syncCategoryForPreferenceKey(key);
      if (category == null || !_config.enabledCategories.contains(category)) {
        continue;
      }
      final chunkCount = (item['assetChunks'] as num?)?.toInt() ?? 0;
      if (chunkCount <= 0) {
        continue;
      }
      final builder = BytesBuilder(copy: false);
      var failed = false;
      for (var i = 0; i < chunkCount; i++) {
        try {
          final part = await _downloadLegacyAssetChunkWithRetry(
            client,
            _legacyAssetChunkName(hash, i),
          );
          builder.add(part);
        } catch (_) {
          failed = true;
          _warn('download legacy sync asset chunk failed: $key');
          break;
        }
      }
      if (failed) {
        continue;
      }
      final encrypted = builder.takeBytes();
      final result = await Isolate.run(() {
        final decoded = SyncCrypto.decryptBytes(encrypted, password);
        if (decoded == null) {
          return null;
        }
        return <String, dynamic>{
          'hash': sha256.convert(decoded).toString(),
          'base64': base64Encode(decoded),
        };
      });
      if (result == null || result['hash'] != hash) {
        _warn('verify legacy sync asset failed: $key');
        continue;
      }
      final field = item['assetGzip'] == true ? 'bytesGzip' : 'bytes';
      raw[field] = result['base64'];
      raw.remove('assetGzip');
      if (field == 'bytesGzip') {
        raw.remove('bytes');
      } else {
        raw.remove('bytesGzip');
      }
    }
  }

  Future<Uint8List> _downloadLegacyAssetChunkWithRetry(
    WebDavClient client,
    String name,
  ) async {
    Object? last;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        return await client.download(name);
      } catch (error) {
        last = error;
        if (attempt < 2) {
          await Future<void>.delayed(Duration(seconds: attempt + 1));
        }
      }
    }
    throw last ?? StateError('legacy asset download failed');
  }

  static String _legacyAssetChunkName(String hash, int index) {
    return 'asset_$hash.part${index.toString().padLeft(4, '0')}';
  }

  Future<void> _prune(
    WebDavClient client,
    List<RemoteSyncFile> previous,
    String newFileName,
    String trigger,
  ) async {
    _throwIfCanceled();
    final newFile = SyncFileNames.parse(newFileName);
    final version = newFile?.version ?? 0;
    final platform = newFile?.platform ?? currentSyncPlatform();
    final all = <RemoteSyncFile>[
      ...previous,
      if (newFile != null) newFile,
    ];
    final toDelete = SyncFileNames.filesToDelete(
      all,
      mode: _config.retentionMode,
      allPlatformsCount: _config.retentionAll,
      perPlatformCount: _config.retentionFor,
    );
    await _log(
      state: 'pruning',
      action: 'prune',
      trigger: trigger,
      direction: 'delete',
      itemCount: toDelete.length,
      version: version,
      platform: platform.wireName,
      localVersion: _state.version,
      remoteVersion: version,
      mode: _config.mode,
    );
    final deleted = <String>[];
    for (final file in toDelete) {
      _throwIfCanceled();
      try {
        await client.delete(file.fileName);
        deleted.add(file.fileName);
      } catch (error) {
        if (_isCancellation(error)) {
          rethrow;
        }
        final failure = _mapFailure(error);
        await _log(
          state: 'pruneFailed',
          action: 'prune',
          trigger: trigger,
          direction: 'delete',
          success: false,
          fileName: file.fileName,
          version: file.version,
          platform: file.platform.wireName,
          localVersion: _state.version,
          remoteVersion: version,
          mode: _config.mode,
          errorKind: failure.kind,
        );
        _warn('prune ${file.fileName} failed: ${failure.kind.name}');
      }
    }
    await _log(
      state: 'pruned',
      action: 'prune',
      trigger: trigger,
      direction: 'delete',
      itemCount: deleted.length,
      fileName: deleted.isEmpty ? null : deleted.join(', '),
      version: version,
      platform: platform.wireName,
      localVersion: _state.version,
      remoteVersion: version,
      mode: _config.mode,
    );
    notifyListeners();
  }

  Future<void> _recordNoop(
    SyncTask task,
    String trigger,
    DateTime started,
    List<RemoteSyncFile> remoteFiles,
  ) async {
    final now = DateTime.now();
    final duration = now.difference(started).inMilliseconds;
    final remoteMax = SyncFileNames.maxVersion(remoteFiles);
    _state = _state.copyWith(lastError: null, lastSyncAt: now);
    await _persistState();
    _updateTask(task.id, phase: 'upToDate', progress: 1);
    await _log(
      state: 'noop',
      action: SyncTaskAction.sync.wireName,
      trigger: trigger,
      direction: 'check',
      durationMs: duration,
      remoteCount: remoteFiles.length,
      localVersion: _state.version,
      remoteVersion: remoteMax == 0 ? null : remoteMax,
      mode: _config.mode,
    );
    await _log(
      state: 'completed',
      action: SyncTaskAction.sync.wireName,
      trigger: trigger,
      direction: 'check',
      durationMs: duration,
      remoteCount: remoteFiles.length,
      localVersion: _state.version,
      remoteVersion: remoteMax == 0 ? null : remoteMax,
      mode: _config.mode,
    );
  }

  Future<void> _recordCanceled(
    SyncTask task,
    String trigger,
    DateTime started,
  ) async {
    await _cleanupCanceledUpload();
    _updateTask(
      task.id,
      status: SyncTaskStatus.canceled,
      phase: 'canceled',
      cancelable: false,
      finishedAt: DateTime.now(),
    );
    final current = _currentTask(task.id);
    final parsed = current.fileName == null
        ? null
        : SyncFileNames.parse(current.fileName!);
    await _log(
      state: 'canceled',
      action: current.action.wireName,
      trigger: trigger,
      direction: _directionForTask(current),
      success: false,
      fileName: current.fileName,
      version: parsed?.version,
      platform: (parsed?.platform ?? currentSyncPlatform()).wireName,
      bytes: current.bytes,
      durationMs: DateTime.now().difference(started).inMilliseconds,
      localVersion: _state.version,
      mode: _config.mode,
    );
    notifyListeners();
  }

  Future<void> _recordFailure(
    Object error,
    SyncTask task,
    String trigger,
    DateTime started,
  ) async {
    final now = DateTime.now();
    final failure = _mapFailure(error);
    if (error is SyncSnapshotFormatException) {
      _warn('snapshot decode failed: ${error.message}');
    } else if (error is! WebDavException) {
      _warn('sync failed: ${error.runtimeType}');
    }
    _state = _state.copyWith(lastError: failure.kind.name);
    await _persistState();
    _failureController.add(failure);
    _updateTask(
      task.id,
      phase: 'failed',
      error: failure.kind.name,
    );
    final current = _currentTask(task.id);
    final parsed = current.fileName == null
        ? null
        : SyncFileNames.parse(current.fileName!);
    await _log(
      state: 'failed',
      action: current.action.wireName,
      trigger: trigger,
      direction: _directionForTask(current),
      success: false,
      fileName: current.fileName,
      version: parsed?.version,
      platform: (parsed?.platform ?? currentSyncPlatform()).wireName,
      bytes: current.bytes,
      durationMs: now.difference(started).inMilliseconds,
      localVersion: _state.version,
      mode: _config.mode,
      errorKind: failure.kind,
    );
    notifyListeners();
  }

  SyncFailure _mapFailure(Object error) {
    final now = DateTime.now();
    if (error is WebDavException) {
      return SyncFailure.fromWebDav(error, now);
    }
    if (error is SyncSnapshotFormatException) {
      final wrongPassword = error.message.contains('同步密码');
      return SyncFailure(
        kind: wrongPassword ? SyncFailureKind.password : SyncFailureKind.format,
        message: error.message,
        time: now,
      );
    }
    return SyncFailure.unknown(error, now);
  }

  SyncTask _currentTask(int id) {
    return _tasks.firstWhere(
      (task) => task.id == id,
      orElse: () => SyncTask(
        id: id,
        action: SyncTaskAction.sync,
        trigger: 'unknown',
        status: SyncTaskStatus.running,
        startedAt: DateTime.now(),
      ),
    );
  }

  SyncTask _startTask(SyncTaskAction action, String trigger) {
    final task = SyncTask(
      id: ++_nextTaskId,
      action: action,
      trigger: trigger,
      status: SyncTaskStatus.running,
      startedAt: DateTime.now(),
      phase: 'preparing',
    );
    _tasks.insert(0, task);
    if (_tasks.length > 50) {
      _tasks.removeLast();
    }
    notifyListeners();
    return task;
  }

  void _updateTask(
    int id, {
    SyncTaskAction? action,
    SyncTaskStatus? status,
    String? phase,
    double? progress,
    String? fileName,
    int? bytes,
    String? error,
    bool? cancelable,
    DateTime? finishedAt,
  }) {
    final index = _tasks.indexWhere((task) => task.id == id);
    if (index < 0) {
      return;
    }
    _tasks[index] = _tasks[index].copyWith(
      action: action,
      status: status,
      phase: phase,
      progress: progress,
      fileName: fileName,
      bytes: bytes,
      error: error,
      cancelable: cancelable,
      finishedAt: finishedAt,
    );
    notifyListeners();
  }

  void _finishedTask(SyncTask task) {
    final index = _tasks.indexWhere((item) => item.id == task.id);
    if (index < 0) {
      return;
    }
    final current = _tasks[index];
    if (!current.isRunning) {
      return;
    }
    final upToDate = current.phase == 'upToDate';
    _tasks[index] = current.copyWith(
      status: current.error == null
          ? SyncTaskStatus.completed
          : SyncTaskStatus.failed,
      finishedAt: DateTime.now(),
      phase: current.error == null
          ? (upToDate ? 'upToDate' : 'completed')
          : 'failed',
    );
    notifyListeners();
  }

  void _onDataChanged(SyncCategory category) {
    if (!_initialized ||
        !_config.isConfigured ||
        _isApplyingRemote ||
        !_config.isCategoryEnabled(category)) {
      return;
    }
    _changeEpoch++;
    final wasPending = _state.pendingChanges;
    _state = _state.copyWith(
      pendingChanges: true,
      lastLocalChangeAt: DateTime.now(),
    );
    if (!wasPending) {
      unawaited(_persistState());
      unawaited(
        _log(
          state: 'pending',
          action: 'sync',
          trigger: 'change',
          direction: 'upload',
          mode: _config.mode,
          category: category,
        ),
      );
    }
    _schedulePendingUpload();
    notifyListeners();
  }

  void _markPending({
    String trigger = 'import',
    SyncCategory? category,
  }) {
    _changeEpoch++;
    _state = _state.copyWith(
      pendingChanges: true,
      lastLocalChangeAt: DateTime.now(),
    );
    unawaited(_persistState());
    unawaited(
      _log(
        state: 'pending',
        action: 'sync',
        trigger: trigger,
        direction: 'upload',
        mode: _config.mode,
        category: category,
      ),
    );
  }

  void _schedulePendingUpload() {
    if (!_config.autoSyncEnabled) {
      return;
    }
    final hadActiveTimer = _debounceTimer != null ||
        _maxPendingTimer != null ||
        _dataSaverTimer != null;
    switch (_config.mode) {
      case WebDavSyncMode.realtime:
        _debounceTimer?.cancel();
        _debounceTimer = Timer(realtimeDebounce, () {
          _debounceTimer = null;
          _triggerAuto('change');
        });
        _maxPendingTimer ??= Timer(realtimeMaxPending, () {
          _maxPendingTimer = null;
          _debounceTimer?.cancel();
          _debounceTimer = null;
          _triggerAuto('change');
        });
      case WebDavSyncMode.dataSaver:
        _dataSaverTimer ??= Timer(dataSaverMaxPending, () {
          _dataSaverTimer = null;
          _triggerAuto('change');
        });
      case WebDavSyncMode.manual:
        break;
    }
    if (!hadActiveTimer) {
      unawaited(
        _log(
          state: 'scheduled',
          action: 'sync',
          trigger: 'change',
          direction: 'upload',
          mode: _config.mode,
        ),
      );
    }
  }

  void _triggerAuto(String trigger) {
    if (!_config.autoSyncEnabled || !_state.pendingChanges) {
      return;
    }
    unawaited(syncNow(trigger: trigger));
  }

  void _cancelUploadTimers() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _maxPendingTimer?.cancel();
    _maxPendingTimer = null;
    _dataSaverTimer?.cancel();
    _dataSaverTimer = null;
  }

  Future<void> _persistState() {
    final snapshot = _state;
    _stateWrite = _stateWrite.then((_) async {
      try {
        await _localStore.saveState(snapshot);
      } catch (_) {
        _warn('save sync state failed');
      }
    });
    return _stateWrite;
  }

  static int _compareNewestFirst(RemoteSyncFile a, RemoteSyncFile b) {
    final byVersion = b.version.compareTo(a.version);
    if (byVersion != 0) {
      return byVersion;
    }
    return b.day.compareTo(a.day);
  }

  static String _directionForTask(SyncTask task) {
    return switch (task.action) {
      SyncTaskAction.download || SyncTaskAction.restore => 'download',
      SyncTaskAction.upload || SyncTaskAction.forceUpload => 'upload',
      SyncTaskAction.sync => 'check',
    };
  }

  static String _newDeviceId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  static void _warn(String message) {
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().w(message);
    }
  }
}


class _SnapshotIsolateFailure implements Exception {
  const _SnapshotIsolateFailure(this.message);

  final String message;
}

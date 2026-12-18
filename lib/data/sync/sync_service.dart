import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/sync/sync_config.dart';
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
  static const Duration remoteCheckInterval = Duration(minutes: 10);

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
  bool _isApplyingRemote = false;
  int _changeEpoch = 0;
  int _nextTaskId = 0;
  DateTime? _lastRemoteCheckAt;
  Timer? _debounceTimer;
  Timer? _maxPendingTimer;
  Timer? _dataSaverTimer;
  StreamSubscription<SyncCategory>? _eventsSubscription;
  Future<void> _stateWrite = Future<void>.value();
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
    _lastRemoteCheckAt = DateTime.now();
    await syncNow(trigger: 'startup');
  }

  Future<void> onAppResumed() async {
    await initialize();
    if (!_config.autoSyncEnabled) {
      return;
    }
    final now = DateTime.now();
    final due = _lastRemoteCheckAt == null ||
        now.difference(_lastRemoteCheckAt!) > remoteCheckInterval;
    if (_state.pendingChanges || due) {
      _lastRemoteCheckAt = now;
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
      return null;
    } catch (error) {
      return _mapFailure(error);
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
    final client = _client();
    final files = await _listRemote(client);
    files.sort(_compareNewestFirst);
    return files;
  }

  Future<List<SyncLogEntry>> loadLogs() => _localStore.loadLogs();

  Future<void> clearLogs() async {
    await _localStore.clearLogs();
    notifyListeners();
  }

  Future<void> syncNow({String trigger = 'manual'}) async {
    await initialize();
    if (!_config.isConfigured || _isSyncing) {
      return;
    }
    _isSyncing = true;
    final task = _startTask(SyncTaskAction.sync, trigger);
    final started = DateTime.now();
    await _messageCard.start();
    try {
      final client = _client();
      final remoteFiles = await _listRemote(client);
      _lastRemoteCheckAt = DateTime.now();
      _updateTask(task.id, phase: 'checking');
      await _adoptPendingPublish(remoteFiles);
      final remoteMax = SyncFileNames.maxVersion(remoteFiles);
      if (remoteFiles.isNotEmpty && remoteMax > _state.version) {
        await _downloadLatest(client, remoteFiles, task, trigger);
      } else if (_state.pendingChanges ||
          remoteFiles.isEmpty ||
          _state.version > remoteMax) {
        _updateTask(task.id, action: SyncTaskAction.upload);
        await _upload(
          client,
          remoteFiles,
          task,
          trigger,
        );
      } else {
        await _recordNoop(task, trigger, started);
      }
    } catch (error) {
      await _recordFailure(error, task, trigger, started);
    } finally {
      _isSyncing = false;
      _finishedTask(task);
      await _messageCard.stop();
      notifyListeners();
    }
  }

  Future<void> forceUpload({String trigger = 'force'}) async {
    await initialize();
    if (!_config.isConfigured || _isSyncing) {
      return;
    }
    _isSyncing = true;
    final task = _startTask(SyncTaskAction.forceUpload, trigger);
    final started = DateTime.now();
    await _messageCard.start();
    try {
      final client = _client();
      final remoteFiles = await _listRemote(client);
      _updateTask(task.id, phase: 'checking', action: SyncTaskAction.upload);
      await _upload(client, remoteFiles, task, trigger);
    } catch (error) {
      await _recordFailure(error, task, trigger, started);
    } finally {
      _isSyncing = false;
      _finishedTask(task);
      await _messageCard.stop();
      notifyListeners();
    }
  }

  Future<void> restoreRemote(RemoteSyncFile file, {String trigger = 'restore'}) async {
    await initialize();
    if (!_config.isConfigured || _isSyncing) {
      return;
    }
    _isSyncing = true;
    final task = _startTask(SyncTaskAction.restore, trigger);
    final started = DateTime.now();
    await _messageCard.start();
    try {
      final client = _client();
      await _downloadFile(client, file, task, trigger);
    } catch (error) {
      await _recordFailure(error, task, trigger, started);
    } finally {
      _isSyncing = false;
      _finishedTask(task);
      await _messageCard.stop();
      notifyListeners();
    }
  }

  WebDavClient _client() {
    return WebDavClient(
      url: _config.url,
      username: _config.username,
      password: _config.password,
    );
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
    if (pendingFile == null) {
      return false;
    }
    final now = DateTime.now();
    _state = _state.copyWith(
      version: pendingFile.version,
      pendingChanges: false,
      pendingPublishFileName: null,
      pendingPublishVersion: null,
      lastSyncAt: now,
      lastError: null,
    );
    await _persistState();
    await _localStore.addLog(
      SyncLogEntry(
        time: now,
        action: 'sync',
        trigger: 'recovery',
        direction: 'upload',
        success: true,
        fileName: pendingName,
        version: pendingFile.version,
        platform: pendingFile.platform.wireName,
      ),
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
    await _messageCard.start();
    _updateTask(
      task.id,
      action: SyncTaskAction.download,
      phase: 'downloading',
      fileName: file.fileName,
      bytes: file.size,
    );
    final bytes = await client.download(file.fileName);
    _updateTask(task.id, phase: 'applying', progress: 0.6);
    final payload = utf8.decode(bytes);
    final snapshot = SyncSnapshotCodec.decode(payload, _config.syncPassword);
    _isApplyingRemote = true;
    try {
      await _snapshotService.apply(
        snapshot,
        enabledCategories: _config.enabledCategories,
      );
    } finally {
      _isApplyingRemote = false;
    }
    SyncEvents.instance.appDataApplied();
    final now = DateTime.now();
    _state = _state.copyWith(
      version: file.version,
      pendingChanges: false,
      pendingPublishFileName: null,
      pendingPublishVersion: null,
      lastSyncAt: now,
      lastError: null,
    );
    await _persistState();
    _updateTask(task.id, phase: 'completed', progress: 1);
    await _localStore.addLog(
      SyncLogEntry(
        time: now,
        action: 'sync',
        trigger: trigger,
        direction: 'download',
        success: true,
        fileName: file.fileName,
        version: file.version,
        platform: file.platform.wireName,
        bytes: bytes.length,
      ),
    );
    notifyListeners();
  }

  Future<void> _upload(
    WebDavClient client,
    List<RemoteSyncFile> files,
    SyncTask task,
    String trigger,
  ) async {
    final remoteMax = SyncFileNames.maxVersion(files);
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
    await _messageCard.start();
    _updateTask(
      task.id,
      action: SyncTaskAction.upload,
      phase: 'building',
      progress: 0.2,
    );
    final snapshot = await _snapshotService.build(
      config: _config,
      version: version,
      deviceId: _state.deviceId,
      platform: platform,
    );
    final payload = SyncSnapshotCodec.encode(snapshot, _config.syncPassword);
    final bytes = Uint8List.fromList(utf8.encode(payload));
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
    );
    await _persistState();
    await client.upload(fileName, bytes);
    try {
      await client.upload(SyncFileNames.latestFileName, bytes);
    } catch (error) {
      _warn('upload latest.masiro failed: $error');
    }
    final changedDuring = _changeEpoch != epoch;
    final now = DateTime.now();
    _state = _state.copyWith(
      version: version,
      pendingChanges: changedDuring,
      pendingPublishFileName: null,
      pendingPublishVersion: null,
      lastSyncAt: now,
      lastError: null,
    );
    await _persistState();
    _updateTask(task.id, phase: 'pruning', progress: 0.9);
    await _prune(client, files, fileName, trigger);
    _updateTask(task.id, phase: 'completed', progress: 1);
    await _localStore.addLog(
      SyncLogEntry(
        time: now,
        action: _currentTask(task.id).action.wireName,
        trigger: trigger,
        direction: 'upload',
        success: true,
        fileName: fileName,
        version: version,
        platform: platform.wireName,
        bytes: bytes.length,
      ),
    );
    if (changedDuring) {
      _schedulePendingUpload();
    } else {
      _cancelUploadTimers();
    }
    notifyListeners();
  }

  Future<void> _prune(
    WebDavClient client,
    List<RemoteSyncFile> previous,
    String newFileName,
    String trigger,
  ) async {
    final now = DateTime.now();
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
    if (toDelete.isEmpty) {
      return;
    }
    final deleted = <String>[];
    for (final file in toDelete) {
      try {
        await client.delete(file.fileName);
        deleted.add(file.fileName);
      } catch (error) {
        _warn('prune ${file.fileName} failed: $error');
      }
    }
    if (deleted.isNotEmpty) {
      await _localStore.addLog(
        SyncLogEntry(
          time: now,
          action: 'prune',
          trigger: trigger,
          direction: 'delete',
          success: true,
          fileName: deleted.join(', '),
          version: version,
          platform: platform.wireName,
        ),
      );
      notifyListeners();
    }
  }

  Future<void> _recordNoop(
    SyncTask task,
    String trigger,
    DateTime started,
  ) async {
    final now = DateTime.now();
    _state = _state.copyWith(lastError: null, lastSyncAt: now);
    await _persistState();
    _updateTask(task.id, phase: 'upToDate', progress: 1);
    await _localStore.addLog(
      SyncLogEntry(
        time: now,
        action: 'sync',
        trigger: trigger,
        direction: 'check',
        success: true,
        durationMs: now.difference(started).inMilliseconds,
      ),
    );
  }

  Future<void> _recordFailure(
    Object error,
    SyncTask task,
    String trigger,
    DateTime started,
  ) async {
    final now = DateTime.now();
    final failure = _mapFailure(error);
    _lastRemoteCheckAt = null;
    _state = _state.copyWith(lastError: failure.message);
    await _persistState();
    _failureController.add(failure);
    _updateTask(
      task.id,
      phase: 'failed',
      error: failure.message,
    );
    final current = _currentTask(task.id);
    await _localStore.addLog(
      SyncLogEntry(
        time: now,
        action: current.action.wireName,
        trigger: trigger,
        direction: _directionForTask(current),
        success: false,
        fileName: current.fileName,
        platform: currentSyncPlatform().wireName,
        bytes: current.bytes,
        durationMs: now.difference(started).inMilliseconds,
        error: failure.message,
      ),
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
    String? phase,
    double? progress,
    String? fileName,
    int? bytes,
    String? error,
  }) {
    final index = _tasks.indexWhere((task) => task.id == id);
    if (index < 0) {
      return;
    }
    _tasks[index] = _tasks[index].copyWith(
      action: action,
      phase: phase,
      progress: progress,
      fileName: fileName,
      bytes: bytes,
      error: error,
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
    _tasks[index] = current.copyWith(
      status: current.error == null
          ? SyncTaskStatus.completed
          : SyncTaskStatus.failed,
      finishedAt: DateTime.now(),
      phase: current.error == null ? 'completed' : 'failed',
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
    _state = _state.copyWith(pendingChanges: true);
    if (!wasPending) {
      unawaited(_persistState());
    }
    _schedulePendingUpload();
    notifyListeners();
  }

  void _markPending() {
    _changeEpoch++;
    _state = _state.copyWith(pendingChanges: true);
    unawaited(_persistState());
  }

  void _schedulePendingUpload() {
    if (!_config.autoSyncEnabled) {
      return;
    }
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
      } catch (error) {
        _warn('save sync state failed: $error');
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

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/network/response/chapter_detail_response.dart';
import 'package:masiro/data/repository/adapter/chapter_detail_response_adapter.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';
import 'package:masiro/data/repository/model/volume.dart';
import 'package:masiro/data/repository/novel_detail_cache.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/cookie.dart';
import 'package:masiro/misc/desktop_notification_service.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/url.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 离线下载状态。
enum OfflineDownloadStatus { downloading, paused, completed, failed }

/// 下载任务（按小说聚合）。
class OfflineDownloadTask {
  OfflineDownloadTask({
    required this.novelId,
    required this.title,
    required this.coverUrl,
    required this.chapterIds,
    required this.chapterModes,
    required this.chapterTitles,
    required this.completedChapterIds,
    Set<int>? autoChapterIds,
    this.status = OfflineDownloadStatus.paused,
    this.currentChapterId,
    this.currentChapterTitle,
    this.error,
  }) : autoChapterIds = autoChapterIds ?? <int>{};

  final int novelId;
  String title;
  String coverUrl;

  /// 选中下载的章节，按详情页卷/章顺序排列。
  final List<int> chapterIds;

  /// 每章下载模式：true = 文字+图，false = 仅文字。
  final Map<int, bool> chapterModes;

  /// 选中章节的标题，离线列表直接显示，避免为了列表再去解析卷结构。
  final Map<int, String> chapterTitles;

  /// 已经写完离线文件的章节。
  final Set<int> completedChapterIds;

  /// 阅读时自动存下的章节（用户没有手动选过下载）。
  ///
  /// 有网络时仍以站点内容为准，离线文件只在加载失败时使用。
  final Set<int> autoChapterIds;

  OfflineDownloadStatus status;
  int? currentChapterId;
  String? currentChapterTitle;
  String? error;

  /// 运行期标记：删除任务/清空缓存后让还在跑的下载循环尽快退出。
  bool deleted = false;

  int get totalChapters => chapterIds.length;
  int get completedChapters => completedChapterIds.length;
  double get progress =>
      totalChapters == 0 ? 1 : completedChapters / totalChapters;

  bool get isCompleted => status == OfflineDownloadStatus.completed;

  Map<String, dynamic> toJson() => {
        'novelId': novelId,
        'title': title,
        'coverUrl': coverUrl,
        'chapterIds': chapterIds,
        'chapterModes': {
          for (final entry in chapterModes.entries) '${entry.key}': entry.value,
        },
        'chapterTitles': {
          for (final entry in chapterTitles.entries)
            '${entry.key}': entry.value,
        },
        'completedChapterIds': completedChapterIds.toList(),
        'autoChapterIds': autoChapterIds.toList(),
        'status': status.name,
        'currentChapterId': currentChapterId,
        'currentChapterTitle': currentChapterTitle,
        'error': error,
      };

  factory OfflineDownloadTask.fromJson(Map<String, dynamic> json) {
    final chapterIds = <int>[];
    final rawChapterIds = json['chapterIds'];
    if (rawChapterIds is List) {
      for (final value in rawChapterIds) {
        final id = value is int ? value : int.tryParse('$value');
        if (id != null) {
          chapterIds.add(id);
        }
      }
    }
    final chapterModes = <int, bool>{};
    final rawModes = json['chapterModes'];
    if (rawModes is Map) {
      for (final entry in rawModes.entries) {
        final id = int.tryParse('${entry.key}');
        if (id != null) {
          chapterModes[id] = entry.value == true;
        }
      }
    }
    final chapterTitles = <int, String>{};
    final rawTitles = json['chapterTitles'];
    if (rawTitles is Map) {
      for (final entry in rawTitles.entries) {
        final id = int.tryParse('${entry.key}');
        if (id != null) {
          chapterTitles[id] = '${entry.value}';
        }
      }
    }
    final completed = <int>{};
    final rawCompleted = json['completedChapterIds'];
    if (rawCompleted is List) {
      for (final value in rawCompleted) {
        final id = value is int ? value : int.tryParse('$value');
        if (id != null) {
          completed.add(id);
        }
      }
    }
    final auto = <int>{};
    final rawAuto = json['autoChapterIds'];
    if (rawAuto is List) {
      for (final value in rawAuto) {
        final id = value is int ? value : int.tryParse('$value');
        if (id != null) {
          auto.add(id);
        }
      }
    }
    final statusName = '${json['status']}';
    final status = OfflineDownloadStatus.values.firstWhere(
      (value) => value.name == statusName,
      orElse: () => OfflineDownloadStatus.paused,
    );
    return OfflineDownloadTask(
      novelId: json['novelId'] is int
          ? json['novelId'] as int
          : int.tryParse('${json['novelId']}') ?? 0,
      title: '${json['title'] ?? ''}',
      coverUrl: '${json['coverUrl'] ?? ''}',
      chapterIds: chapterIds,
      chapterModes: chapterModes,
      chapterTitles: chapterTitles,
      completedChapterIds: completed,
      autoChapterIds: auto,
      status: status,
      currentChapterId: json['currentChapterId'] is int
          ? json['currentChapterId'] as int
          : int.tryParse('${json['currentChapterId']}'),
      currentChapterTitle: json['currentChapterTitle'] as String?,
      error: json['error'] as String?,
    );
  }
}

/// 小说级离线元数据：详情页卷结构离线阅读时还要用来算上一章/下一章。
class OfflineNovelMeta {
  const OfflineNovelMeta({
    required this.novelId,
    required this.title,
    required this.coverUrl,
    required this.volumes,
  });

  final int novelId;
  final String title;
  final String coverUrl;
  final List<Volume> volumes;

  Map<String, dynamic> toJson() => {
        'novelId': novelId,
        'title': title,
        'coverUrl': coverUrl,
        'volumes': volumes.map((volume) => volume.toCacheJson()).toList(),
      };

  static OfflineNovelMeta? fromJson(Map<String, dynamic> json) {
    final volumes = <Volume>[];
    final rawVolumes = json['volumes'];
    if (rawVolumes is List) {
      for (final raw in rawVolumes) {
        if (raw is Map<String, dynamic>) {
          final volume = Volume.fromCacheJson(raw);
          if (volume != null) {
            volumes.add(volume);
          }
        } else if (raw is Map) {
          final volume = Volume.fromCacheJson(Map<String, dynamic>.from(raw));
          if (volume != null) {
            volumes.add(volume);
          }
        }
      }
    }
    final novelId = json['novelId'] is int
        ? json['novelId'] as int
        : int.tryParse('${json['novelId']}') ?? 0;
    return OfflineNovelMeta(
      novelId: novelId,
      title: '${json['title'] ?? ''}',
      coverUrl: '${json['coverUrl'] ?? ''}',
      volumes: volumes,
    );
  }
}

/// 离线目录：`<support>/offline`。缓存清理页和下载管理器共用。
Future<Directory> offlineStorageDirectory() async {
  final support = await getApplicationSupportDirectory();
  return Directory(p.join(support.path, 'offline'));
}

/// 离线下载管理器。文件都落在应用数据目录：
///
///   offline/tasks.json                  下载任务和进度
///   offline/<novelId>/meta.json         小说标题/封面/卷结构
///   offline/<novelId>/<chapterId>.json  章节正文（图片写成相对 images 目录的路径）
///   offline/<novelId>/images/*          文字+图模式下载的图片
class OfflineDownloadManager extends ChangeNotifier
    with WidgetsBindingObserver {
  OfflineDownloadManager._();

  static final OfflineDownloadManager instance = OfflineDownloadManager._();

  final List<OfflineDownloadTask> _tasks = [];
  final Set<int> _running = <int>{};
  final Map<int, OfflineNovelMeta?> _metaCache = <int, OfflineNovelMeta?>{};

  /// iOS 进入后台时已交给原生 background URLSession 的任务。
  /// 回到前台后只自动恢复这些，用户手动暂停的不动。
  final Set<int> _iosAutoPausedTasks = <int>{};
  bool _lifecycleObserved = false;

  /// 安卓前台服务 / 鸿蒙长时任务当前是否由 Dart 拉起。
  bool _nativeBackgroundActive = false;
  bool _nativeBackgroundScheduled = false;
  int _nativeBackgroundPercent = -1;
  String _nativeBackgroundText = '';
  bool _iosSyncRunning = false;

  Directory? _rootDir;
  Future<void>? _loading;
  bool _loaded = false;

  /// 模拟人工一章章查看：所有小说共用一条串行队列，每章之间随机停 3~7 秒。
  final Random _pacingRandom = Random();
  DateTime _nextChapterAt = DateTime.fromMillisecondsSinceEpoch(0);
  Future<void> _downloadQueue = Future<void>.value();

  /// 图片下载单独用一个不带日志拦截器的 Dio：一次下载会有很多图，
  /// 用主 Dio 会把每张图都写进同步日志。图片是公开静态资源，不需要登录态。
  static final Dio _imageDio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 60),
      followRedirects: true,
      validateStatus: (status) => status != null && status < 400,
      headers: {
        HttpHeaders.userAgentHeader:
            'Mozilla/5.0 (Linux; Android 12) AppleWebKit/537.36 '
                '(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
      },
    ),
  );

  Logger? get _logger =>
      getIt.isRegistered<Logger>() ? getIt<Logger>() : null;

  bool get loaded => _loaded;

  List<OfflineDownloadTask> get tasks => List.unmodifiable(_tasks);

  List<OfflineDownloadTask> get activeTasks => _tasks
      .where((task) => task.status != OfflineDownloadStatus.completed)
      .toList(growable: false);

  List<OfflineDownloadTask> get completedTasks => _tasks
      .where((task) => task.status == OfflineDownloadStatus.completed)
      .toList(growable: false);

  OfflineDownloadTask? taskForNovel(int novelId) {
    for (final task in _tasks) {
      if (task.novelId == novelId) {
        return task;
      }
    }
    return null;
  }

  Future<Directory> _root() async {
    final cached = _rootDir;
    if (cached != null && await cached.exists()) {
      return cached;
    }
    final dir = await offlineStorageDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _rootDir = dir;
    if (Platform.isIOS) {
      // 清缓存后再下载会重建 offline/，这里重新打一次不备份标记。
      unawaited(_excludeIosBackupPath(dir));
    }
    return dir;
  }

  Future<Directory> _novelDir(int novelId, {bool create = true}) async {
    final root = await _root();
    final dir = Directory(p.join(root.path, '$novelId'));
    if (create && !await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _tasksFile() async {
    final root = await _root();
    return File(p.join(root.path, 'tasks.json'));
  }

  Future<Map<String, dynamic>?> _readJson(File file) async {
    if (!await file.exists()) {
      return null;
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } catch (error) {
      _logger?.w('offline json read failed: ${file.path} -> $error');
    }
    return null;
  }

  Future<void> _writeJson(File file, Object value) async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(value), flush: true);
    if (await file.exists()) {
      await file.delete();
    }
    await tmp.rename(file.path);
  }

  Future<void> ensureLoaded() {
    if (_loaded) {
      return Future.value();
    }
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      final file = await _tasksFile();
      final decoded = await _readJson(file);
      if (decoded != null) {
        final list = decoded['tasks'];
        if (list is List) {
          _tasks.clear();
          for (final raw in list) {
            if (raw is Map) {
              _tasks.add(
                OfflineDownloadTask.fromJson(Map<String, dynamic>.from(raw)),
              );
            }
          }
        }
      }
    } catch (error) {
      _logger?.w('offline tasks load failed: $error');
    }
    // 上次被杀进程时还在下载的任务，重启后先挂起，等用户点继续。
    for (final task in _tasks) {
      if (task.status == OfflineDownloadStatus.downloading) {
        task.status = OfflineDownloadStatus.paused;
        task.currentChapterId = null;
        task.currentChapterTitle = null;
      }
    }
    _loaded = true;
    if (Platform.isIOS && !_lifecycleObserved) {
      _lifecycleObserved = true;
      WidgetsBinding.instance.addObserver(this);
    }
    if (Platform.isIOS) {
      // 等首帧后再调原生，避免 AppDelegate 的方法通道还没挂好。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_excludeIosBackup());
        if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
          unawaited(_handleIosForeground());
        }
      });
    }
    _normalizeLoadedTasks();
    if (_tasks.isNotEmpty) {
      try {
        await _saveTasks();
      } catch (error) {
        _logger?.w('offline tasks save on load failed: $error');
      }
    }
    notifyListeners();
    if (Platform.isAndroid || isOhos || Platform.isIOS) {
      // 新的引擎/进程启动时先清掉可能残留的后台服务/卡片；任务已按暂停处理。
      await _syncNativeBackground(forceStop: true);
    }
  }

  void _normalizeLoadedTasks() {
    for (final task in _tasks) {
      task.chapterIds.removeWhere(
        (id) => !task.chapterModes.containsKey(id),
      );
      task.completedChapterIds.removeWhere(
        (id) => !task.chapterIds.contains(id),
      );
      if (task.chapterIds.isNotEmpty &&
          task.completedChapterIds.length == task.chapterIds.length &&
          task.status != OfflineDownloadStatus.completed) {
        task.status = OfflineDownloadStatus.completed;
      } else if (task.chapterIds.isNotEmpty &&
          task.completedChapterIds.length < task.chapterIds.length &&
          task.status == OfflineDownloadStatus.completed) {
        task.status = OfflineDownloadStatus.paused;
      }
    }
  }

  Future<void> _excludeIosBackup() async {
    final root = await _root();
    await _excludeIosBackupPath(root);
  }

  Future<void> _excludeIosBackupPath(Directory root) async {
    try {
      await const MethodChannel('com.qingnovel.masiro/files').invokeMethod<void>(
        'excludeFromBackup',
        {'path': root.path},
      );
      _logger?.i('offline iOS backup exclusion applied: ${root.path}');
    } catch (error) {
      _logger?.w('offline iOS backup exclusion failed: $error');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!Platform.isIOS) {
      return;
    }
    if (state == AppLifecycleState.paused) {
      unawaited(_handleIosBackground());
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_handleIosForeground());
    }
  }

  /// 进入后台前把待下载章节交给原生 background URLSession。
  ///
  /// Dart 在后台会被系统挂起，所以后台由原生继续拉原始章节页和图片；回前台后
  /// 再在 Dart 里解析成离线 JSON。这样不需要把整段 HTML 解析逻辑重写到 Swift。
  Future<void> _handleIosBackground() async {
    if (!_loaded) {
      return;
    }
    final active = _tasks
        .where(
          (task) =>
              !task.deleted &&
              task.status == OfflineDownloadStatus.downloading,
        )
        .toList(growable: false);
    if (active.isEmpty) {
      return;
    }
    await _saveIosBackgroundTaskIds(
      active.map((task) => task.novelId).toSet(),
    );
    await _startIosBackgroundDownloads(active);
    var changed = false;
    for (final task in active) {
      _iosAutoPausedTasks.add(task.novelId);
      task.status = OfflineDownloadStatus.paused;
      task.currentChapterId = null;
      task.currentChapterTitle = null;
      changed = true;
    }
    if (changed) {
      await _saveTasks();
      notifyListeners();
    }
  }

  Future<void> _handleIosForeground() async {
    if (!_loaded) {
      return;
    }
    final ids = <int>{
      ..._iosAutoPausedTasks,
      ...await _readAndClearIosBackgroundTaskIds(),
    };
    _iosAutoPausedTasks.clear();
    await _stopIosBackgroundDownloads();
    // 原生后台卡片在 stop 时移除；回前台后由 Dart 按真实任务进度重建。
    _nativeBackgroundActive = false;
    _nativeBackgroundPercent = -1;
    _nativeBackgroundText = '';
    // 给被取消的 background task 一点时间收尾，再解析已经落盘的文件。
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await _syncIosBackgroundFiles();
    for (final id in ids) {
      unawaited(resume(id));
    }
  }

  Future<void> _saveIosBackgroundTaskIds(Set<int> ids) async {
    try {
      final root = await _root();
      await _writeJson(
        File(p.join(root.path, 'ios_background_tasks.json')),
        {'novelIds': ids.toList()},
      );
    } catch (error) {
      _logger?.w('iOS background marker save failed: $error');
    }
  }

  Future<Set<int>> _readAndClearIosBackgroundTaskIds() async {
    try {
      final root = await _root();
      final file = File(p.join(root.path, 'ios_background_tasks.json'));
      final json = await _readJson(file);
      if (await file.exists()) {
        await file.delete();
      }
      final list = json?['novelIds'];
      if (list is List) {
        return list.whereType<num>().map((id) => id.toInt()).toSet();
      }
    } catch (error) {
      _logger?.w('iOS background marker read failed: $error');
    }
    return <int>{};
  }

  Future<void> _startIosBackgroundDownloads(
    List<OfflineDownloadTask> active,
  ) async {
    try {
      final chapters = <Map<String, Object>>[];
      for (final task in active) {
        for (final chapterId in task.chapterIds) {
          if (task.completedChapterIds.contains(chapterId)) {
            continue;
          }
          chapters.add({
            'novelId': task.novelId,
            'chapterId': chapterId,
            'includeImages': task.chapterModes[chapterId] ?? false,
            'url': '${MasiroUrl.novelReadingUrl}?cid=$chapterId',
            'referer':
                'https://masiro.me/admin/novelView?novel_id=${task.novelId}',
          });
        }
      }
      if (chapters.isEmpty) {
        return;
      }
      final cookies = await getCookies();
      final cookie = cookies.map((c) => '${c.name}=${c.value}').join('; ');
      final root = await _root();
      final counts = _downloadCardCounts(active);
      await const MethodChannel('com.qingnovel.masiro/files').invokeMethod<void>(
        'startIosBackgroundDownload',
        {
          'root': root.path,
          'cookie': cookie,
          'chapters': chapters,
          'cardText': _downloadNativeText(active),
          'cardCompleted': counts.completed,
          'cardTotal': counts.total,
        },
      );
      _logger?.i('iOS background handoff: ${chapters.length} chapters');
    } catch (error) {
      _logger?.w('iOS background handoff failed: $error');
    }
  }

  Future<void> _stopIosBackgroundDownloads() async {
    try {
      await const MethodChannel('com.qingnovel.masiro/files').invokeMethod<void>(
        'stopIosBackgroundDownload',
      );
    } catch (error) {
      _logger?.w('iOS background stop failed: $error');
    }
  }

  /// 把 iOS 后台下载的原始 HTML/图片转换成离线章节 JSON。
  Future<void> _syncIosBackgroundFiles() async {
    if (_iosSyncRunning) {
      return;
    }
    _iosSyncRunning = true;
    var changed = false;
    try {
      for (final task in List<OfflineDownloadTask>.of(_tasks)) {
        if (task.deleted) {
          continue;
        }
        final novelDir = await _novelDir(task.novelId, create: false);
        final bgDir = Directory(p.join(novelDir.path, 'bg'));
        if (!await bgDir.exists()) {
          continue;
        }
        var convertedAny = false;
        for (final chapterId in List<int>.of(task.chapterIds)) {
          if (task.completedChapterIds.contains(chapterId)) {
            continue;
          }
          final includeImages = task.chapterModes[chapterId] ?? false;
          if (await _convertIosBackgroundChapter(
            task,
            chapterId,
            includeImages,
          )) {
            task.completedChapterIds.add(chapterId);
            convertedAny = true;
            changed = true;
          }
        }
        if (convertedAny &&
            task.chapterIds.isNotEmpty &&
            task.completedChapterIds.length == task.chapterIds.length) {
          task.status = OfflineDownloadStatus.completed;
          task.currentChapterId = null;
          task.currentChapterTitle = null;
          task.error = null;
        }
      }
      if (changed) {
        await _saveTasks();
        notifyListeners();
      }
    } finally {
      _iosSyncRunning = false;
    }
  }

  Future<bool> _convertIosBackgroundChapter(
    OfflineDownloadTask task,
    int chapterId,
    bool includeImages,
  ) async {
    try {
      final novelDir = await _novelDir(task.novelId);
      final bgDir = Directory(p.join(novelDir.path, 'bg'));
      final rawFile = File(p.join(bgDir.path, '$chapterId.html'));
      if (!await rawFile.exists()) {
        return false;
      }
      final mappingFile = File(p.join(bgDir.path, '$chapterId.images.json'));
      final images = <String, String>{};
      if (includeImages) {
        if (!await mappingFile.exists()) {
          return false;
        }
        final decoded = jsonDecode(await mappingFile.readAsString());
        if (decoded is! Map) {
          return false;
        }
        for (final entry in decoded.entries) {
          final key = entry.key;
          final value = entry.value;
          if (key is String && value is String) {
            images[key] = value;
          }
        }
      }
      final response = ChapterDetailResponse.fromHtml(
        await rawFile.readAsString(),
      );
      if (response.chapterId != chapterId) {
        return false;
      }
      final detail = chapterDetailResponseToChapterDetail(response);
      final elements = <ChapterContentElement>[];
      for (final element in detail.content.elements) {
        if (element is ImageContent) {
          if (!includeImages) {
            // 纯文字模式不保留图片。
            continue;
          }
          final remote = _absoluteImageUrl(element.src);
          final fileName = images[remote];
          if (fileName == null) {
            // 还有图没下来，先不认领成离线章节，回前台继续排队补。
            return false;
          }
          final imageFile = File(
            p.join(novelDir.path, 'images', fileName),
          );
          if (!await imageFile.exists()) {
            return false;
          }
          elements.add(ImageContent(src: p.join('images', fileName)));
        } else {
          elements.add(element);
        }
      }
      final offline = ChapterDetail(
        chapterId: detail.chapterId,
        title: detail.title,
        content: ChapterContent(elements: elements),
        textContent: detail.textContent,
        csrfToken: detail.csrfToken,
        volumes: const <Volume>[],
        paymentInfo: detail.paymentInfo,
        createdAt: detail.createdAt,
        updatedAt: detail.updatedAt,
        likeCount: detail.likeCount,
        shareUrl: detail.shareUrl,
        liked: detail.liked,
        rewardUserId: detail.rewardUserId,
      );
      await _writeJson(
        File(p.join(novelDir.path, '$chapterId.json')),
        _chapterToJson(offline),
      );
      await rawFile.delete();
      if (await mappingFile.exists()) {
        await mappingFile.delete();
      }
      return true;
    } catch (error) {
      _logger?.w(
        'iOS background chapter convert failed: '
        'novel=${task.novelId} chapter=$chapterId $error',
      );
      return false;
    }
  }

  @override
  void notifyListeners() {
    super.notifyListeners();
    if (Platform.isAndroid || isOhos || Platform.isIOS) {
      _scheduleNativeBackgroundSync();
    }
  }

  void _scheduleNativeBackgroundSync() {
    if (_nativeBackgroundScheduled) {
      return;
    }
    _nativeBackgroundScheduled = true;
    scheduleMicrotask(() async {
      _nativeBackgroundScheduled = false;
      await _syncNativeBackground();
    });
  }

  String _downloadNativeText(List<OfflineDownloadTask> active) {
    if (active.isEmpty) {
      return '';
    }
    return active.length == 1
        ? '正在下载《${active.first.title}》'
        : '正在下载 ${active.length} 本小说';
  }

  ({int completed, int total}) _downloadCardCounts(
    List<OfflineDownloadTask> active,
  ) {
    var completed = 0;
    var total = 0;
    for (final task in active) {
      completed += task.completedChapters;
      total += task.totalChapters;
    }
    return (completed: completed, total: total);
  }

  int _downloadCardPercent(List<OfflineDownloadTask> active) {
    final counts = _downloadCardCounts(active);
    if (counts.total == 0) {
      return 0;
    }
    return ((counts.completed * 100) / counts.total).round().clamp(0, 100).toInt();
  }

  /// 让 Android 前台服务 / 鸿蒙长时任务 / iOS 下载卡片 / 桌面系统通知
  /// 跟任务进度一致。
  ///
  /// forceStop 用于新进程启动时清掉可能残留的原生服务；正常状态变化时
  /// 只在进度/文案变化时更新，避免反复 startForeground 与通知刷新。
  Future<void> _syncNativeBackground({bool forceStop = false}) async {
    if (!_loaded) {
      return;
    }
    // iOS 后台由原生 background URLSession 独立驱动下载卡片，Dart 此时可能
    // 已被挂起；不要拿 Dart 的旧进度把原生卡片停掉或改小。
    if (!forceStop && Platform.isIOS && _iosAutoPausedTasks.isNotEmpty) {
      return;
    }
    final active = _tasks
        .where(
          (task) =>
              !task.deleted &&
              task.status == OfflineDownloadStatus.downloading,
        )
        .toList(growable: false);
    final shouldStart = active.isNotEmpty && !forceStop;
    final text = shouldStart ? _downloadNativeText(active) : '';
    final progress = shouldStart ? _downloadCardPercent(active) : -1;

    if (isDesktop) {
      if (shouldStart) {
        await DesktopNotificationService.instance.showDownload(text, progress);
      } else {
        await DesktopNotificationService.instance.hideDownload();
      }
      _nativeBackgroundActive = shouldStart;
      _nativeBackgroundText = shouldStart ? text : '';
      _nativeBackgroundPercent = shouldStart ? progress : -1;
      return;
    }

    if (!forceStop && shouldStart == _nativeBackgroundActive) {
      if (!shouldStart) {
        return;
      }
      if (text == _nativeBackgroundText &&
          progress == _nativeBackgroundPercent) {
        return;
      }
    }

    try {
      const channel = MethodChannel('com.qingnovel.masiro/files');
      if (shouldStart) {
        final method =
            _nativeBackgroundActive ? 'updateBackgroundDownload' : 'startBackgroundDownload';
        await channel.invokeMethod<void>(
          method,
          <String, Object>{'text': text, 'progress': progress},
        );
        _nativeBackgroundActive = true;
        _nativeBackgroundText = text;
        _nativeBackgroundPercent = progress;
      } else {
        await channel.invokeMethod<void>('stopBackgroundDownload');
        _nativeBackgroundActive = false;
        _nativeBackgroundText = '';
        _nativeBackgroundPercent = -1;
      }
    } catch (error) {
      _logger?.w('native background download sync failed: $error');
    }
  }

  Future<void> _saveTasks() async {
    final file = await _tasksFile();
    await _writeJson(
      file,
      {'tasks': _tasks.map((task) => task.toJson()).toList()},
    );
  }

  Future<OfflineNovelMeta?> readMeta(int novelId) async {
    if (_metaCache.containsKey(novelId)) {
      return _metaCache[novelId];
    }
    final dir = await _novelDir(novelId, create: false);
    final file = File(p.join(dir.path, 'meta.json'));
    final json = await _readJson(file);
    final meta = json == null ? null : OfflineNovelMeta.fromJson(json);
    _metaCache[novelId] = meta;
    return meta;
  }

  Future<void> _writeMeta(
    int novelId,
    NovelDetail novel,
  ) async {
    final dir = await _novelDir(novelId);
    final meta = OfflineNovelMeta(
      novelId: novelId,
      title: novel.header.title,
      coverUrl: novel.header.coverImg.toUrl(),
      volumes: novel.volumes,
    );
    await _writeJson(File(p.join(dir.path, 'meta.json')), meta.toJson());
    _metaCache[novelId] = meta;
  }

  /// 把一本小说加入下载。已存在的任务会合并章节/更新模式；
  /// 已下载的章节如果模式变了会被删掉重新下载。
  Future<bool> enqueue({
    required int novelId,
    required NovelDetail novel,
    required Iterable<int> chapterIds,
    required bool includeImages,
  }) async {
    await ensureLoaded();
    // 下载章节页面会被站点算作阅读，把服务端 last_read_cid 改成下载章节。
    // 下载前先把用户当前进度固定在本机（已有本机记录则保留），
    // 详情页以后优先读本机记录，只有实际打开阅读页才会更新。
    try {
      final user = await getIt<UserRepository>().getCurrentUser();
      final userId = user?.userId ?? defaultUserId;
      await PreferencesRepository().setLastReadChapterIfAbsent(
        userId,
        novelId,
        novel.lastReadChapterId,
      );
    } catch (error) {
      _logger?.w('offline preserve progress failed: $error');
    }
    final orderedChapters = <Chapter>[];
    final chapterById = <int, Chapter>{};
    for (final volume in novel.volumes) {
      for (final chapter in volume.chapters) {
        orderedChapters.add(chapter);
        chapterById[chapter.id] = chapter;
      }
    }
    final order = <int, int>{
      for (var i = 0; i < orderedChapters.length; i++)
        orderedChapters[i].id: i,
    };
    final selected = chapterIds.where(chapterById.containsKey).toSet();
    if (selected.isEmpty) {
      return false;
    }

    var task = taskForNovel(novelId);
    if (task == null) {
      task = OfflineDownloadTask(
        novelId: novelId,
        title: novel.header.title,
        coverUrl: novel.header.coverImg.toUrl(),
        chapterIds: <int>[],
        chapterModes: <int, bool>{},
        chapterTitles: <int, String>{},
        completedChapterIds: <int>{},
        status: OfflineDownloadStatus.paused,
      );
      _tasks.add(task);
    }

    task.title = novel.header.title;
    task.coverUrl = novel.header.coverImg.toUrl();

    for (final chapterId in selected) {
      final previousMode = task.chapterModes[chapterId];
      if (previousMode == null) {
        if (!task.chapterIds.contains(chapterId)) {
          task.chapterIds.add(chapterId);
        }
      } else if (previousMode != includeImages) {
        task.completedChapterIds.remove(chapterId);
        await _deleteChapterFiles(novelId, chapterId);
      }
      task.chapterModes[chapterId] = includeImages;
      // 手动选过的章节按「优先读本地」处理。
      task.autoChapterIds.remove(chapterId);
      task.chapterTitles[chapterId] =
          chapterById[chapterId]!.title;
    }
    task.chapterIds.sort(
      (a, b) => (order[a] ?? (1 << 30)).compareTo(order[b] ?? (1 << 30)),
    );

    await _writeMeta(novelId, novel);
    // 连同详情一起保存，离线时也能打开详情页。
    await getIt<MasiroRepository>().saveNovelDetailLocally(novelId, novel);

    final allDone = task.chapterIds.isNotEmpty &&
        task.completedChapterIds.length == task.chapterIds.length;
    if (allDone) {
      task.status = OfflineDownloadStatus.completed;
      task.currentChapterId = null;
      task.currentChapterTitle = null;
      task.error = null;
    } else {
      task.status = OfflineDownloadStatus.downloading;
      task.error = null;
    }
    await _saveTasks();
    notifyListeners();
    final started = task.status == OfflineDownloadStatus.downloading;
    if (started) {
      unawaited(_runTask(task));
    }
    return started;
  }

  /// 本章是否只是阅读时自动存下的（见 [OfflineDownloadTask.autoChapterIds]）。
  bool isAutoSaved(int novelId, int chapterId) =>
      taskForNovel(novelId)?.autoChapterIds.contains(chapterId) ?? false;

  Future<void> _readSaveQueue = Future<void>.value();

  /// 把阅读页刚加载好的章节存成离线章节（文字 + 图），不再请求章节页。
  ///
  /// 付费墙、等级限制和空正文不保存。[loadMeta] 只在这本书还没有下载记录时
  /// 调用，用来取书名和封面。失败只记日志，不影响阅读。
  Future<void> saveReadChapter({
    required int novelId,
    required ChapterDetail detail,
    required Future<({String title, String coverUrl})> Function() loadMeta,
  }) {
    // 串行执行：连续翻章时不会给同一本书建出两个任务。
    return _readSaveQueue = _readSaveQueue.then((_) async {
      try {
        await _saveReadChapter(novelId, detail, loadMeta);
      } catch (error, stackTrace) {
        _logger?.w(
          'offline auto save failed: novel=$novelId '
          'chapter=${detail.chapterId}',
          error: error,
          stackTrace: stackTrace,
        );
      }
    });
  }

  Future<void> _saveReadChapter(
    int novelId,
    ChapterDetail detail,
    Future<({String title, String coverUrl})> Function() loadMeta,
  ) async {
    final chapterId = detail.chapterId;
    if (detail.paymentInfo != null ||
        detail.levelLimited ||
        !detail.content.elements.any((element) => element is! HeadingContent)) {
      return;
    }
    await ensureLoaded();
    var task = taskForNovel(novelId);
    if (task != null && task.completedChapterIds.contains(chapterId)) {
      if (!task.autoChapterIds.contains(chapterId)) {
        return;
      }
      // 内容没有变化就不重写，也不重新下载图片。
      final saved = await readChapter(novelId, chapterId);
      if (saved != null &&
          saved.textContent == detail.textContent &&
          listEquals(_linksOf(saved), _linksOf(detail)) &&
          saved.updatedAt == detail.updatedAt) {
        return;
      }
    }
    if (task == null) {
      final meta = await loadMeta();
      // 等书名期间用户可能手动加了下载，重新取一次。
      task = taskForNovel(novelId);
      if (task == null) {
        task = OfflineDownloadTask(
          novelId: novelId,
          title: meta.title,
          coverUrl: _absoluteImageUrl(meta.coverUrl),
          chapterIds: <int>[],
          chapterModes: <int, bool>{},
          chapterTitles: <int, String>{},
          completedChapterIds: <int>{},
          status: OfflineDownloadStatus.completed,
        );
        // 先登记再写文件：保存途中清空缓存/删除任务时能及时停下。
        _tasks.add(task);
      }
    }

    // 已在手动下载队列里的章节沿用用户选的模式。
    final queuedMode = task.autoChapterIds.contains(chapterId)
        ? null
        : task.chapterModes[chapterId];
    final includeImages = queuedMode ?? true;
    try {
      await _saveChapter(task, detail, includeImages: includeImages);
      if (task.deleted) {
        return;
      }
      await _writeReadMeta(task, detail.volumes);
    } catch (_) {
      if (task.chapterIds.isEmpty) {
        _tasks.remove(task);
      }
      rethrow;
    }
    // 保存期间用户手动选了本章：交给下载队列处理。
    if (task.deleted ||
        (queuedMode == null &&
            task.chapterModes.containsKey(chapterId) &&
            !task.autoChapterIds.contains(chapterId))) {
      return;
    }

    if (!task.chapterIds.contains(chapterId)) {
      task.chapterIds.add(chapterId);
      final order = <int, int>{};
      for (final volume in detail.volumes) {
        for (final chapter in volume.chapters) {
          order[chapter.id] = order.length;
        }
      }
      task.chapterIds.sort(
        (a, b) => (order[a] ?? (1 << 30)).compareTo(order[b] ?? (1 << 30)),
      );
    }
    task.chapterModes[chapterId] = includeImages;
    task.chapterTitles[chapterId] = detail.title;
    task.completedChapterIds.add(chapterId);
    if (queuedMode == null) {
      task.autoChapterIds.add(chapterId);
    }
    // 正在下载的任务由下载循环自己收尾。
    if (task.status != OfflineDownloadStatus.downloading &&
        _nextPending(task) == null) {
      task.status = OfflineDownloadStatus.completed;
      task.error = null;
    }
    await _saveTasks();
    notifyListeners();
  }

  /// 更新离线目录用的卷结构；章节页没带目录时保留原来的。
  Future<void> _writeReadMeta(
    OfflineDownloadTask task,
    List<Volume> volumes,
  ) async {
    final existing = await readMeta(task.novelId);
    if (existing != null &&
        (volumes.isEmpty || listEquals(existing.volumes, volumes))) {
      return;
    }
    final meta = OfflineNovelMeta(
      novelId: task.novelId,
      title: task.title,
      coverUrl: task.coverUrl,
      volumes: volumes,
    );
    final dir = await _novelDir(task.novelId);
    await _writeJson(File(p.join(dir.path, 'meta.json')), meta.toJson());
    _metaCache[task.novelId] = meta;
  }

  /// 继续未完成的下载。
  Future<void> resume(int novelId) async {
    await ensureLoaded();
    final task = taskForNovel(novelId);
    if (task == null || task.status == OfflineDownloadStatus.completed) {
      return;
    }
    task.status = OfflineDownloadStatus.downloading;
    task.error = null;
    await _saveTasks();
    notifyListeners();
    unawaited(_runTask(task));
  }

  /// 暂停下载（当前正在取的那一章会先写完）。
  Future<void> pause(int novelId) async {
    await ensureLoaded();
    final task = taskForNovel(novelId);
    if (task == null || task.status == OfflineDownloadStatus.completed) {
      return;
    }
    task.status = OfflineDownloadStatus.paused;
    task.currentChapterId = null;
    task.currentChapterTitle = null;
    await _saveTasks();
    notifyListeners();
  }

  /// 删除整本小说的下载（含进度和已下载文字/图片）。
  Future<void> deleteTask(int novelId) async {
    await ensureLoaded();
    final task = taskForNovel(novelId);
    if (task == null) {
      return;
    }
    task.deleted = true;
    task.status = OfflineDownloadStatus.paused;
    _iosAutoPausedTasks.remove(novelId);
    _tasks.remove(task);
    await _saveTasks();
    _metaCache.remove(novelId);
    try {
      final dir = await _novelDir(novelId, create: false);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (error) {
      _logger?.w('offline delete failed: $error');
    }
    notifyListeners();
  }

  /// 读取本地章节；没有就返回 null，由调用方走网络。
  Future<ChapterDetail?> readChapter(int novelId, int chapterId) async {
    try {
      final dir = await _novelDir(novelId, create: false);
      final file = File(p.join(dir.path, '$chapterId.json'));
      if (!await file.exists()) {
        return null;
      }
      final json = await _readJson(file);
      if (json == null) {
        return null;
      }
      final meta = await readMeta(novelId);
      final chapter = _chapterFromJson(
        json,
        meta?.volumes ?? const <Volume>[],
        dir.path,
      );
      if (chapter != null) {
        _logger?.i('offline read: novel=$novelId chapter=$chapterId');
      }
      return chapter;
    } catch (error) {
      _logger?.w('offline read failed: $error');
      return null;
    }
  }

  /// 占用空间：阅读时自动存下的（可当缓存清理）和手动下载的分开算。
  Future<({int autoSaved, int downloaded})> storageUsage() async {
    await ensureLoaded();
    var autoSaved = 0;
    var downloaded = 0;
    for (final task in List.of(_tasks)) {
      final dir = await _novelDir(task.novelId, create: false);
      if (!await dir.exists()) {
        continue;
      }
      final onlyAuto = _onlyAutoSaved(task);
      await for (final entity
          in dir.list(recursive: true, followLinks: false)) {
        if (entity is! File) {
          continue;
        }
        final int size;
        try {
          size = await entity.length();
        } on FileSystemException {
          // 统计途中被删掉的文件不算。
          continue;
        }
        // 正文是 `<章节>.json`，图片是 `<章节>_<序号>.*`。
        final chapterId =
            int.tryParse(p.basename(entity.path).split(RegExp('[._]')).first);
        if (onlyAuto || task.autoChapterIds.contains(chapterId)) {
          autoSaved += size;
        } else {
          downloaded += size;
        }
      }
    }
    return (autoSaved: autoSaved, downloaded: downloaded);
  }

  bool _onlyAutoSaved(OfflineDownloadTask task) =>
      task.chapterIds.every(task.autoChapterIds.contains);

  /// 缓存清理页使用：只清掉阅读时自动存下的章节，手动下载的保留。
  Future<void> clearAutoSaved() {
    // 和自动保存排队，避免边存边删。
    final clear = _readSaveQueue.then((_) => _clearAutoSaved());
    _readSaveQueue = clear.catchError((Object error) {
      _logger?.w('offline auto clear failed: $error');
    });
    return clear;
  }

  Future<void> _clearAutoSaved() async {
    await ensureLoaded();
    for (final task in List.of(_tasks)) {
      if (_onlyAutoSaved(task)) {
        await deleteTask(task.novelId);
        continue;
      }
      for (final chapterId in Set.of(task.autoChapterIds)) {
        // 清理途中用户可能手动选了这一章。
        if (!task.autoChapterIds.remove(chapterId)) {
          continue;
        }
        task.chapterIds.remove(chapterId);
        task.completedChapterIds.remove(chapterId);
        task.chapterModes.remove(chapterId);
        task.chapterTitles.remove(chapterId);
        await _deleteChapterFiles(task.novelId, chapterId);
      }
    }
    await _saveTasks();
    await NovelDetailCacheStore.instance.clear(
      keepIds: {for (final task in _tasks) task.novelId},
    );
    notifyListeners();
  }

  /// 清掉所有下载和任务状态，包括手动下载的。
  Future<void> clearAll() async {
    await ensureLoaded();
    for (final task in _tasks) {
      task.deleted = true;
      task.status = OfflineDownloadStatus.paused;
    }
    _tasks.clear();
    _iosAutoPausedTasks.clear();
    _metaCache.clear();
    try {
      final root = await _root();
      _rootDir = null;
      if (await root.exists()) {
        await root.delete(recursive: true);
      }
    } catch (error) {
      _logger?.w('offline clear failed: $error');
    }
    try {
      await NovelDetailCacheStore.instance.clear();
    } catch (error) {
      _logger?.w('novel detail cache clear failed: $error');
    }
    notifyListeners();
  }

  Future<void> _runTask(OfflineDownloadTask task) async {
    if (task.deleted || _running.contains(task.novelId)) {
      return;
    }
    _running.add(task.novelId);
    try {
      while (!task.deleted &&
          task.status == OfflineDownloadStatus.downloading) {
        final chapterId = _nextPending(task);
        if (chapterId == null) {
          task.status = OfflineDownloadStatus.completed;
          task.currentChapterId = null;
          task.currentChapterTitle = null;
          task.error = null;
          await _saveTasks();
          notifyListeners();
          unawaited(_ensureNovelDetailSaved(task.novelId));
          break;
        }
        try {
          final downloaded = await _serializedDownload<ChapterDetail?>(
            () async {
              if (task.deleted ||
                  task.status != OfflineDownloadStatus.downloading) {
                return null;
              }
              // 像人手点下一章一样：等一会儿再请求，且全局只有一章在下载。
              await _waitForPacing();
              if (task.deleted ||
                  task.status != OfflineDownloadStatus.downloading) {
                return null;
              }
              task.currentChapterId = chapterId;
              task.currentChapterTitle = task.chapterTitles[chapterId];
              notifyListeners();
              final detail =
                  await getIt<MasiroRepository>().getChapterDetail(
                task.novelId,
                chapterId,
              );
              if (task.deleted) {
                return null;
              }
              final includeImages = task.chapterModes[chapterId] ?? false;
              await _saveChapter(
                task,
                detail,
                includeImages: includeImages,
              );
              if (task.deleted) {
                return null;
              }
              return detail;
            },
          );
          if (task.deleted) {
            break;
          }
          if (downloaded == null) {
            if (task.status != OfflineDownloadStatus.downloading) {
              break;
            }
            continue;
          }
          task.completedChapterIds.add(chapterId);
          task.currentChapterId = null;
          task.currentChapterTitle = null;
          task.error = null;
          _nextChapterAt =
              DateTime.now().add(_humanPacingDelay());
          await _saveTasks();
          notifyListeners();
        } catch (error, stackTrace) {
          if (task.deleted) {
            break;
          }
          task.status = OfflineDownloadStatus.failed;
          task.error = '$error';
          task.currentChapterId = null;
          task.currentChapterTitle = null;
          _nextChapterAt = DateTime.now().add(_humanPacingDelay());
          _logger?.e(
            'offline download failed: novel=${task.novelId} '
            'chapter=$chapterId',
            error: error,
            stackTrace: stackTrace,
          );
          await _saveTasks();
          notifyListeners();
          break;
        }
      }
    } finally {
      _running.remove(task.novelId);
      // 暂停/继续/队列偶发交错时，别把 downloading 的任务留在那里没人跑。
      if (!task.deleted &&
          task.status == OfflineDownloadStatus.downloading) {
        unawaited(_runTask(task));
      }
    }
  }

  /// 旧版本下载的小说没有存过详情，下载完成时补一份。
  Future<void> _ensureNovelDetailSaved(int novelId) async {
    try {
      if (!await NovelDetailCacheStore.instance.exists(novelId)) {
        // 取详情时会自动存到本机。
        await getIt<MasiroRepository>().getNovelDetail(novelId);
      }
    } catch (error) {
      _logger?.w('offline novel detail save failed: $error');
    }
  }

  /// 没有详情缓存时，用离线目录里的书名、封面和卷结构拼一份。
  Future<NovelDetail?> readNovelDetail(int novelId) async {
    final meta = await readMeta(novelId);
    if (meta == null || meta.volumes.isEmpty) {
      return null;
    }
    return NovelDetail(
      header: NovelDetailHeader(
        title: meta.title,
        author: '',
        translators: const [],
        status: '',
        originalBook: '',
        brief: '',
        isFavorite: false,
        csrfToken: '',
        coverImg: meta.coverUrl,
      ),
      volumes: meta.volumes,
      lastReadChapterId: 0,
    );
  }

  /// 所有下载任务共用一条串行链，保证任何时刻只请求一章。
  Future<T> _serializedDownload<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _downloadQueue = _downloadQueue.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  Future<void> _waitForPacing() async {
    while (true) {
      final now = DateTime.now();
      final wait = _nextChapterAt.difference(now);
      if (wait <= Duration.zero) {
        return;
      }
      await Future<void>.delayed(wait);
    }
  }

  /// 3~7 秒随机间隔，避免一整本瞬间刷完，也看起来像人在一页页看。
  Duration _humanPacingDelay() {
    final seconds = 3 + _pacingRandom.nextDouble() * 4;
    return Duration(milliseconds: (seconds * 1000).round());
  }

  int? _nextPending(OfflineDownloadTask task) {
    for (final chapterId in task.chapterIds) {
      if (!task.completedChapterIds.contains(chapterId)) {
        return chapterId;
      }
    }
    return null;
  }

  Future<void> _saveChapter(
    OfflineDownloadTask task,
    ChapterDetail detail, {
    required bool includeImages,
  }) async {
    final novelDir = await _novelDir(task.novelId);
    final imagesDir = Directory(p.join(novelDir.path, 'images'));
    var imageIndex = 0;
    final elements = <ChapterContentElement>[];
    for (final element in detail.content.elements) {
      if (task.deleted) {
        return;
      }
      if (element is ImageContent) {
        if (!includeImages) {
          continue;
        }
        final remote = _absoluteImageUrl(element.src);
        String? relative;
        if (_isRemote(remote)) {
          relative = await _downloadImage(
            task,
            imagesDir,
            chapterId: detail.chapterId,
            url: remote,
            index: imageIndex,
          );
        }
        imageIndex++;
        elements.add(
          relative == null
              ? ImageContent(src: remote)
              : ImageContent(src: relative),
        );
      } else {
        elements.add(element);
      }
    }
    final offline = ChapterDetail(
      chapterId: detail.chapterId,
      title: detail.title,
      content: ChapterContent(elements: elements),
      textContent: detail.textContent,
      csrfToken: detail.csrfToken,
      volumes: const <Volume>[],
      paymentInfo: detail.paymentInfo,
      createdAt: detail.createdAt,
      updatedAt: detail.updatedAt,
      likeCount: detail.likeCount,
      shareUrl: detail.shareUrl,
      liked: detail.liked,
      rewardUserId: detail.rewardUserId,
    );
    if (task.deleted) {
      return;
    }
    final file = File(p.join(novelDir.path, '${detail.chapterId}.json'));
    await _writeJson(file, _chapterToJson(offline));
    if (Platform.isIOS) {
      try {
        final bgDir = Directory(p.join(novelDir.path, 'bg'));
        final raw = File(p.join(bgDir.path, '${detail.chapterId}.html'));
        if (await raw.exists()) {
          await raw.delete();
        }
        final mapping = File(p.join(bgDir.path, '${detail.chapterId}.images.json'));
        if (await mapping.exists()) {
          await mapping.delete();
        }
      } catch (_) {
        // 清理后台暂存失败不影响本章离线文件。
      }
    }
  }

  Future<String?> _downloadImage(
    OfflineDownloadTask task,
    Directory imagesDir, {
    required int chapterId,
    required String url,
    required int index,
  }) async {
    final extension = _imageExtension(url);
    final fileName = '${chapterId}_$index$extension';
    final relative = p.join('images', fileName);
    if (!await imagesDir.exists()) {
      await imagesDir.create(recursive: true);
    }
    final file = File(p.join(imagesDir.path, fileName));
    for (var attempt = 0; attempt < 2; attempt++) {
      if (task.deleted) {
        return null;
      }
      try {
        final response = await _imageDio.get<List<int>>(
          url,
          options: Options(
            responseType: ResponseType.bytes,
            headers: {
              'Referer': 'https://masiro.me/admin/novelReading?cid=$chapterId',
            },
          ),
        );
        if (task.deleted) {
          return null;
        }
        final bytes = response.data;
        if (bytes == null || bytes.isEmpty) {
          throw const FormatException('empty image');
        }
        await file.writeAsBytes(bytes, flush: false);
        return relative;
      } catch (error) {
        if (attempt == 1) {
          _logger?.w('offline image failed: $url -> $error');
        }
      }
    }
    return null;
  }

  Future<void> _deleteChapterFiles(int novelId, int chapterId) async {
    try {
      final dir = await _novelDir(novelId, create: false);
      if (!await dir.exists()) {
        return;
      }
      final chapterFile = File(p.join(dir.path, '$chapterId.json'));
      if (await chapterFile.exists()) {
        await chapterFile.delete();
      }
      final imagesDir = Directory(p.join(dir.path, 'images'));
      if (await imagesDir.exists()) {
        final prefix = '${chapterId}_';
        await for (final entity in imagesDir.list()) {
          if (entity is File && p.basename(entity.path).startsWith(prefix)) {
            try {
              await entity.delete();
            } catch (_) {
              // 删除失败不阻塞重新下载
            }
          }
        }
      }
    } catch (error) {
      _logger?.w('offline chapter cleanup failed: $error');
    }
  }
}

List<TextLink> _linksOf(ChapterDetail detail) => [
      for (final element in detail.content.elements)
        if (element is TextContent) ...element.links,
    ];

String _absoluteImageUrl(String src) {
  if (src.startsWith('http://') || src.startsWith('https://')) {
    return src;
  }
  if (src.startsWith('//')) {
    return 'https:$src';
  }
  if (src.startsWith('/')) {
    return '${MasiroUrl.baseUrlWithoutSlash}$src';
  }
  if (src.isEmpty) {
    return src;
  }
  return '${MasiroUrl.baseUrlWithoutSlash}/$src';
}

bool _isRemote(String src) =>
    src.startsWith('http://') || src.startsWith('https://');

String _imageExtension(String url) {
  final path = Uri.tryParse(url)?.path ?? url;
  final extension = p.extension(path).toLowerCase();
  const allowed = {'.jpg', '.jpeg', '.png', '.gif', '.webp', '.bmp'};
  return allowed.contains(extension) ? extension : '.jpg';
}

int? _intValue(Object? value) {
  if (value is int) {
    return value;
  }
  return int.tryParse('$value');
}

Map<String, dynamic> _chapterToJson(ChapterDetail chapter) => {
      'chapterId': chapter.chapterId,
      'title': chapter.title,
      'textContent': chapter.textContent,
      'csrfToken': chapter.csrfToken,
      'createdAt': chapter.createdAt,
      'updatedAt': chapter.updatedAt,
      'likeCount': chapter.likeCount,
      'shareUrl': chapter.shareUrl,
      'liked': chapter.liked,
      'rewardUserId': chapter.rewardUserId,
      'paymentInfo': chapter.paymentInfo == null
          ? null
          : {
              'cost': chapter.paymentInfo!.cost,
              'type': chapter.paymentInfo!.type,
              'chapterId': chapter.paymentInfo!.chapterId,
            },
      'content': [
        for (final element in chapter.content.elements) _elementToJson(element),
      ],
    };

ChapterDetail? _chapterFromJson(
  Map<String, dynamic> json,
  List<Volume> volumes,
  String novelDir,
) {
  final elements = <ChapterContentElement>[];
  final rawContent = json['content'];
  if (rawContent is List) {
    for (final raw in rawContent) {
      if (raw is! Map) {
        continue;
      }
      final element = _elementFromJson(
        Map<String, dynamic>.from(raw),
        novelDir,
      );
      if (element != null) {
        elements.add(element);
      }
    }
  }
  final chapterId = _intValue(json['chapterId']);
  if (chapterId == null) {
    return null;
  }
  final rawPayment = json['paymentInfo'];
  PaymentInfo? paymentInfo;
  if (rawPayment is Map) {
    final map = Map<String, dynamic>.from(rawPayment);
    paymentInfo = PaymentInfo(
      cost: _intValue(map['cost']) ?? 0,
      type: _intValue(map['type']) ?? 0,
      chapterId: _intValue(map['chapterId']) ?? chapterId,
    );
  }
  return ChapterDetail(
    chapterId: chapterId,
    title: '${json['title'] ?? ''}',
    content: ChapterContent(elements: elements),
    textContent: '${json['textContent'] ?? ''}',
    csrfToken: '${json['csrfToken'] ?? ''}',
    volumes: volumes,
    paymentInfo: paymentInfo,
    createdAt: json['createdAt'] as String?,
    updatedAt: json['updatedAt'] as String?,
    likeCount: _intValue(json['likeCount']),
    shareUrl: json['shareUrl'] as String?,
    liked: json['liked'] == true,
    rewardUserId: _intValue(json['rewardUserId']),
  );
}

Map<String, dynamic> _elementToJson(ChapterContentElement element) {
  return switch (element) {
    TextContent() => {
        'type': 'text',
        'text': element.text,
        'notes': [
          for (final note in element.notes)
            {
              'start': note.start,
              'end': note.end,
              'note': note.note,
            },
        ],
        if (element.links.isNotEmpty)
          'links': [
            for (final link in element.links)
              {'start': link.start, 'end': link.end, 'url': link.url},
          ],
      },
    HeadingContent() => {
        'type': 'heading',
        'level': element.level,
        'text': element.text,
      },
    ImageContent() => {
        'type': 'image',
        'src': element.src,
      },
  };
}

ChapterContentElement? _elementFromJson(
  Map<String, dynamic> json,
  String novelDir,
) {
  switch (json['type']) {
    case 'text':
      final notes = <RubyNote>[];
      final rawNotes = json['notes'];
      if (rawNotes is List) {
        for (final raw in rawNotes) {
          if (raw is! Map) {
            continue;
          }
          final map = Map<String, dynamic>.from(raw);
          notes.add(
            RubyNote(
              start: _intValue(map['start']) ?? 0,
              end: _intValue(map['end']) ?? 0,
              note: '${map['note'] ?? ''}',
            ),
          );
        }
      }
      return TextContent(
        text: '${json['text'] ?? ''}',
        notes: notes,
        links: [
          if (json['links'] case final List<dynamic> rawLinks)
            for (final raw in rawLinks.whereType<Map<dynamic, dynamic>>())
              TextLink(
                start: _intValue(raw['start']) ?? 0,
                end: _intValue(raw['end']) ?? 0,
                url: '${raw['url'] ?? ''}',
              ),
        ],
      );
    case 'heading':
      return HeadingContent(
        level: _intValue(json['level']) ?? 1,
        text: '${json['text'] ?? ''}',
      );
    case 'image':
      final src = '${json['src'] ?? ''}';
      return ImageContent(
        src: _isRemote(src) || src.isEmpty
            ? src
            : (p.isAbsolute(src) ? src : p.join(novelDir, src)),
      );
    default:
      return null;
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:logger/logger.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/sync/sync_events.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/url.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 打开记录的类型。小说、公告、帖子以及其它通过 WebView 打开的页面。
enum OpenHistoryKind { novel, post, web, announcement, forum }

/// 封面统一成完整网址；以前存过站内相对路径，会被当成本地文件而显示破图。
String _coverUrl(Object? raw) {
  final url = '${raw ?? ''}'.trim();
  return url.isEmpty || url.startsWith('file://') ? url : url.toUrl();
}

/// 打开记录里的一条内容。
class OpenHistoryEntry {
  const OpenHistoryEntry({
    required this.kind,
    required this.id,
    required this.title,
    required this.coverUrl,
    required this.openedAt,
    this.novelId,
    this.postId,
    this.announcementId,
    this.forumId,
    this.url = '',
    this.subtitle = '',
  });

  final OpenHistoryKind kind;
  final String id;
  final String title;
  final String coverUrl;
  final DateTime openedAt;
  final int? novelId;
  final int? postId;
  final int? announcementId;
  final int? forumId;
  final String url;
  final String subtitle;

  String get storageKey => '${kind.name}:$id';

  Map<String, dynamic> toJson() => <String, dynamic>{
        'kind': kind.name,
        'id': id,
        'title': title,
        'coverUrl': coverUrl,
        'openedAt': openedAt.millisecondsSinceEpoch,
        if (novelId != null) 'novelId': novelId,
        if (postId != null) 'postId': postId,
        if (announcementId != null) 'announcementId': announcementId,
        if (forumId != null) 'forumId': forumId,
        if (url.isNotEmpty) 'url': url,
        if (subtitle.isNotEmpty) 'subtitle': subtitle,
      };

  static OpenHistoryEntry? fromJson(Map<String, dynamic> json) {
    final rawKind = '${json['kind'] ?? OpenHistoryKind.novel.name}';
    final kind = OpenHistoryKind.values.firstWhere(
      (value) => value.name == rawKind,
      orElse: () => OpenHistoryKind.novel,
    );
    final id = '${json['id'] ?? ''}'.trim();
    final title = '${json['title'] ?? ''}'.trim();
    if (id.isEmpty && title.isEmpty) {
      return null;
    }
    final rawOpenedAt = json['openedAt'];
    final openedAt = rawOpenedAt is num
        ? DateTime.fromMillisecondsSinceEpoch(rawOpenedAt.toInt())
        : DateTime.fromMillisecondsSinceEpoch(0);
    return OpenHistoryEntry(
      kind: kind,
      id: id.isEmpty ? title : id,
      title: title.isEmpty ? id : title,
      coverUrl: _coverUrl(json['coverUrl']),
      openedAt: openedAt,
      novelId: _asInt(json['novelId']),
      postId: _asInt(json['postId']),
      announcementId: _asInt(json['announcementId']),
      forumId: _asInt(json['forumId']),
      url: '${json['url'] ?? ''}',
      subtitle: '${json['subtitle'] ?? ''}',
    );
  }
}

/// 一部小说的书名和封面，供阅读记录与桌面卡片补全使用。
class NovelMeta {
  const NovelMeta({
    required this.novelId,
    required this.title,
    required this.coverUrl,
  });

  final int novelId;
  final String title;
  final String coverUrl;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'novelId': novelId,
        'title': title,
        'coverUrl': coverUrl,
      };

  static NovelMeta? fromJson(Map<String, dynamic> json) {
    final novelId = _asInt(json['novelId']);
    if (novelId == null) {
      return null;
    }
    return NovelMeta(
      novelId: novelId,
      title: '${json['title'] ?? ''}',
      coverUrl: _coverUrl(json['coverUrl']),
    );
  }
}

/// 阅读记录：一部作品最新读到的章节与位置。
class ReadingHistoryEntry {
  const ReadingHistoryEntry({
    required this.novelId,
    required this.novelTitle,
    required this.coverUrl,
    required this.chapterId,
    required this.chapterTitle,
    required this.page,
    required this.pageCount,
    required this.progress,
    required this.horizontal,
    required this.updatedAt,
  });

  final int novelId;
  final String novelTitle;
  final String coverUrl;
  final int chapterId;
  final String chapterTitle;

  /// 当前页（1-based）。横向分页时为实际页码，滚动模式为 0。
  final int page;
  final int pageCount;
  final double progress;
  final bool horizontal;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'novelId': novelId,
        'novelTitle': novelTitle,
        'coverUrl': coverUrl,
        'chapterId': chapterId,
        'chapterTitle': chapterTitle,
        'page': page,
        'pageCount': pageCount,
        'progress': progress,
        'horizontal': horizontal,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
      };

  static ReadingHistoryEntry? fromJson(Map<String, dynamic> json) {
    final novelId = _asInt(json['novelId']);
    final chapterId = _asInt(json['chapterId']);
    if (novelId == null || chapterId == null) {
      return null;
    }
    final rawProgress = json['progress'];
    final progress = rawProgress is num
        ? rawProgress.toDouble().clamp(0.0, 1.0)
        : 0.0;
    final rawUpdatedAt = json['updatedAt'];
    return ReadingHistoryEntry(
      novelId: novelId,
      novelTitle: '${json['novelTitle'] ?? ''}',
      coverUrl: _coverUrl(json['coverUrl']),
      chapterId: chapterId,
      chapterTitle: '${json['chapterTitle'] ?? ''}',
      page: _asInt(json['page']) ?? 0,
      pageCount: _asInt(json['pageCount']) ?? 0,
      progress: progress,
      horizontal: json['horizontal'] != false,
      updatedAt: rawUpdatedAt is num
          ? DateTime.fromMillisecondsSinceEpoch(rawUpdatedAt.toInt())
          : DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// 本地历史记录：打开记录与阅读记录各一套。
///
/// 两者都以当前账号为边界，使用 SharedPreferences 保存；读取位置的精确
/// 恢复仍由原有 ChapterRecord 负责，避免破坏现在的阅读进度。
class HistoryRepository {
  static const int openHistoryLimit = 200;
  static const int readingHistoryLimit = 200;
  static const int playbackHistoryLimit = 200;

  static const String _legacyHistoryKey = 'reading_history';
  static const String _openHistoryPrefix = 'open_history_v2_';
  static const String _readingHistoryPrefix = 'reading_records_v2_';
  static const String _playbackHistoryPrefix = 'tts_playback_records_v1_';
  static const String _novelMetaPrefix = 'novel_meta_v2_';

  static final Set<String> _metaFetches = <String>{};

  String _openKey(int userId) => '$_openHistoryPrefix$userId';
  static final StreamController<void> _readingChanges =
      StreamController<void>.broadcast();

  /// 阅读记录写入后发出；阅读页关闭时的最后一次写入也会通知到。
  static Stream<void> get readingChanges => _readingChanges.stream;

  String _readingKey(int userId) => '$_readingHistoryPrefix$userId';
  String _playbackKey(int userId) => '$_playbackHistoryPrefix$userId';
  String _metaKey(int userId, int novelId) =>
      '$_novelMetaPrefix${userId}_$novelId';

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Future<List<OpenHistoryEntry>> loadOpenHistory(int userId) async {
    return _loadOpenHistory(userId, migrateLegacy: true);
  }

  Future<List<OpenHistoryEntry>> _loadOpenHistory(
    int userId, {
    required bool migrateLegacy,
  }) async {
    final prefs = await _prefs;
    final raw = prefs.getString(_openKey(userId));
    if (raw != null && raw.isNotEmpty) {
      return _parseOpenHistory(raw);
    }
    if (!migrateLegacy) {
      return <OpenHistoryEntry>[];
    }
    final legacyRaw = prefs.getString(_legacyHistoryKey);
    if (legacyRaw == null || legacyRaw.isEmpty) {
      return <OpenHistoryEntry>[];
    }
    final migrated = _parseLegacyHistory(legacyRaw);
    final key = _openKey(userId);
    await prefs.setString(
      key,
      jsonEncode(<Map<String, dynamic>>[
        for (final entry in migrated) entry.toJson(),
      ]),
    );
    await prefs.remove(_legacyHistoryKey);
    SyncEvents.instance.preferenceChanged(_legacyHistoryKey);
    SyncEvents.instance.preferenceChanged(key);
    return migrated;
  }

  Future<void> recordNovelOpen({
    required int userId,
    required int novelId,
    required String title,
    required String coverUrl,
  }) async {
    if (novelId <= 0) {
      return;
    }
    final safeTitle = title.trim();
    await _saveNovelMeta(
      userId,
      NovelMeta(
        novelId: novelId,
        title: safeTitle,
        coverUrl: coverUrl.trim(),
      ),
    );
    final list = await _loadOpenHistory(userId, migrateLegacy: true);
    final id = '$novelId';
    final key = '${OpenHistoryKind.novel.name}:$id';
    list.removeWhere((entry) => entry.storageKey == key);
    list.insert(
      0,
      OpenHistoryEntry(
        kind: OpenHistoryKind.novel,
        id: id,
        novelId: novelId,
        title: safeTitle,
        coverUrl: coverUrl.trim(),
        openedAt: _nextTimestamp(list.firstOrNull?.openedAt),
      ),
    );
    await _saveOpenHistory(userId, list);
  }

  /// 记录 WebView 中打开的帖子。只应由真正的帖子页面调用。
  /// 记录原生公告详情打开。
  Future<void> recordAnnouncementOpen({
    required int userId,
    required int announcementId,
    required String title,
  }) async {
    if (announcementId <= 0) {
      return;
    }
    final list = await _loadOpenHistory(userId, migrateLegacy: true);
    final id = '$announcementId';
    final key = '${OpenHistoryKind.announcement.name}:$id';
    final safeTitle = title.trim();
    list.removeWhere((entry) => entry.storageKey == key);
    list.insert(
      0,
      OpenHistoryEntry(
        kind: OpenHistoryKind.announcement,
        id: id,
        announcementId: announcementId,
        title: safeTitle.isEmpty ? '公告 $announcementId' : safeTitle,
        coverUrl: '',
        openedAt: _nextTimestamp(list.firstOrNull?.openedAt),
        url: 'https://masiro.me/admin/announcementPage?ann_id=$announcementId',
      ),
    );
    await _saveOpenHistory(userId, list);
  }

  /// 记录原生论坛详情打开。
  Future<void> recordForumOpen({
    required int userId,
    required int forumId,
    required String title,
    String coverUrl = '',
  }) async {
    if (forumId <= 0) {
      return;
    }
    final list = await _loadOpenHistory(userId, migrateLegacy: true);
    final id = '$forumId';
    final key = '${OpenHistoryKind.forum.name}:$id';
    final safeTitle = title.trim();
    list.removeWhere((entry) => entry.storageKey == key);
    list.insert(
      0,
      OpenHistoryEntry(
        kind: OpenHistoryKind.forum,
        id: id,
        forumId: forumId,
        title: safeTitle.isEmpty ? '论坛 $forumId' : safeTitle,
        coverUrl: coverUrl.trim(),
        openedAt: _nextTimestamp(list.firstOrNull?.openedAt),
        url: 'https://masiro.me/admin/forum?forum_id=$forumId',
      ),
    );
    await _saveOpenHistory(userId, list);
  }

  /// 记录原生帖子详情打开。
  Future<void> recordPostOpen({
    required int userId,
    required int forumId,
    required int postId,
    required String title,
  }) async {
    if (postId <= 0) {
      return;
    }
    final list = await _loadOpenHistory(userId, migrateLegacy: true);
    final id = '$postId';
    final key = '${OpenHistoryKind.post.name}:$id';
    final safeTitle = title.trim();
    list.removeWhere((entry) => entry.storageKey == key);
    list.insert(
      0,
      OpenHistoryEntry(
        kind: OpenHistoryKind.post,
        id: id,
        postId: postId,
        forumId: forumId > 0 ? forumId : null,
        title: safeTitle.isEmpty ? '帖子 $postId' : safeTitle,
        coverUrl: '',
        openedAt: _nextTimestamp(list.firstOrNull?.openedAt),
        url: 'https://masiro.me/admin/post?post_id=$postId',
      ),
    );
    await _saveOpenHistory(userId, list);
  }

  Future<void> recordWebOpen({
    required int userId,
    required String url,
    required String title,
    String? coverUrl,
  }) async {
    final uri = Uri.tryParse(url);
    final postId = int.tryParse(uri?.queryParameters['post_id'] ?? '');
    final novelId = uri?.path == '/admin/novelView'
        ? int.tryParse(uri?.queryParameters['novel_id'] ?? '')
        : null;
    final kind = novelId != null
        ? OpenHistoryKind.novel
        : uri?.path == '/admin/post'
            ? OpenHistoryKind.post
            : OpenHistoryKind.web;
    final id = novelId != null
        ? '$novelId'
        : postId != null
            ? '$postId'
            : url.trim();
    if (id.isEmpty) {
      return;
    }
    final safeTitle = title.trim().isEmpty ? url.trim() : title.trim();
    if (novelId != null) {
      await _saveNovelMeta(
        userId,
        NovelMeta(
          novelId: novelId,
          title: safeTitle,
          coverUrl: coverUrl?.trim() ?? '',
        ),
      );
    }
    final list = await _loadOpenHistory(userId, migrateLegacy: true);
    final key = '${kind.name}:$id';
    list.removeWhere((entry) => entry.storageKey == key);
    list.insert(
      0,
      OpenHistoryEntry(
        kind: kind,
        id: id,
        novelId: novelId,
        postId: postId,
        title: safeTitle,
        coverUrl: coverUrl?.trim() ?? '',
        openedAt: _nextTimestamp(list.firstOrNull?.openedAt),
        url: url.trim(),
      ),
    );
    await _saveOpenHistory(userId, list);
  }

  Future<void> removeOpenHistory(int userId, String storageKey) async {
    final list = await loadOpenHistory(userId);
    final next = list.where((entry) => entry.storageKey != storageKey).toList();
    await _saveOpenHistory(userId, next);
  }

  Future<void> clearOpenHistory(int userId) async {
    final prefs = await _prefs;
    final key = _openKey(userId);
    await prefs.remove(key);
    await prefs.remove(_legacyHistoryKey);
    SyncEvents.instance.preferenceChanged(key);
    SyncEvents.instance.preferenceChanged(_legacyHistoryKey);
  }

  Future<List<ReadingHistoryEntry>> loadReadingHistory(int userId) async {
    final prefs = await _prefs;
    final raw = prefs.getString(_readingKey(userId));
    if (raw == null || raw.isEmpty) {
      return <ReadingHistoryEntry>[];
    }
    final entries = _parseReadingHistory(raw);
    final enriched = <ReadingHistoryEntry>[];
    for (final entry in entries) {
      if (entry.novelTitle.isEmpty || entry.coverUrl.isEmpty) {
        final meta = await loadNovelMeta(userId, entry.novelId);
        if (meta != null) {
          enriched.add(
            ReadingHistoryEntry(
              novelId: entry.novelId,
              novelTitle: entry.novelTitle.isEmpty ? meta.title : entry.novelTitle,
              coverUrl: entry.coverUrl.isEmpty ? meta.coverUrl : entry.coverUrl,
              chapterId: entry.chapterId,
              chapterTitle: entry.chapterTitle,
              page: entry.page,
              pageCount: entry.pageCount,
              progress: entry.progress,
              horizontal: entry.horizontal,
              updatedAt: entry.updatedAt,
            ),
          );
          continue;
        }
      }
      enriched.add(entry);
    }
    return enriched;
  }

  Future<void> recordReading({
    required int userId,
    required int novelId,
    required int chapterId,
    required String chapterTitle,
    required bool horizontal,
    int page = 0,
    int pageCount = 0,
    double progress = 0,
    String? novelTitle,
    String? coverUrl,
    DateTime? updatedAt,
  }) async {
    if (novelId <= 0 || chapterId <= 0) {
      return;
    }
    final list = await loadReadingHistory(userId);
    final existingIndex =
        list.indexWhere((entry) => entry.novelId == novelId);
    final existing = existingIndex >= 0 ? list[existingIndex] : null;
    final meta = await loadNovelMeta(userId, novelId);
    var resolvedTitle = (novelTitle ?? '').trim();
    if (resolvedTitle.isEmpty) {
      resolvedTitle = existing?.novelTitle ?? meta?.title ?? '';
    }
    var resolvedCover = (coverUrl ?? '').trim();
    if (resolvedCover.isEmpty) {
      resolvedCover = existing?.coverUrl ?? meta?.coverUrl ?? '';
    }

    var nextPage = page;
    var nextPageCount = pageCount;
    var nextProgress = progress.clamp(0.0, 1.0).toDouble();
    if (horizontal &&
        page <= 0 &&
        existing != null &&
        existing.chapterId == chapterId) {
      nextPage = existing.page;
      nextPageCount = existing.pageCount;
      nextProgress = existing.progress;
    }

    final entry = ReadingHistoryEntry(
      novelId: novelId,
      novelTitle: resolvedTitle,
      coverUrl: resolvedCover,
      chapterId: chapterId,
      chapterTitle: chapterTitle.trim(),
      page: horizontal ? nextPage : 0,
      pageCount: horizontal ? nextPageCount : 0,
      progress: nextProgress,
      horizontal: horizontal,
      updatedAt: updatedAt ?? _nextTimestamp(list.firstOrNull?.updatedAt),
    );

    final next = List<ReadingHistoryEntry>.of(list)
      ..removeWhere((item) => item.novelId == novelId)
      ..insert(0, entry);
    await _saveReadingHistory(
      userId,
      next.take(readingHistoryLimit).toList(),
    );

    if (resolvedTitle.isEmpty || resolvedCover.isEmpty) {
      unawaited(
        _ensureNovelMeta(userId, novelId, force: false),
      );
    }
  }

  Future<void> removeReadingHistory(int userId, int novelId) async {
    final list = await loadReadingHistory(userId);
    final next = list.where((entry) => entry.novelId != novelId).toList();
    await _saveReadingHistory(userId, next);
  }

  Future<void> clearReadingHistory(int userId) async {
    final prefs = await _prefs;
    final key = _readingKey(userId);
    await prefs.remove(key);
    SyncEvents.instance.preferenceChanged(key);
    _readingChanges.add(null);
  }

  Future<List<ReadingHistoryEntry>> loadPlaybackHistory(int userId) async {
    final prefs = await _prefs;
    final raw = prefs.getString(_playbackKey(userId));
    if (raw == null || raw.isEmpty) {
      return <ReadingHistoryEntry>[];
    }
    final entries = _parseReadingHistory(raw);
    final enriched = <ReadingHistoryEntry>[];
    for (final entry in entries) {
      if (entry.novelTitle.isEmpty || entry.coverUrl.isEmpty) {
        final meta = await loadNovelMeta(userId, entry.novelId);
        if (meta != null) {
          enriched.add(
            ReadingHistoryEntry(
              novelId: entry.novelId,
              novelTitle:
                  entry.novelTitle.isEmpty ? meta.title : entry.novelTitle,
              coverUrl: entry.coverUrl.isEmpty ? meta.coverUrl : entry.coverUrl,
              chapterId: entry.chapterId,
              chapterTitle: entry.chapterTitle,
              page: entry.page,
              pageCount: entry.pageCount,
              progress: entry.progress,
              horizontal: entry.horizontal,
              updatedAt: entry.updatedAt,
            ),
          );
          continue;
        }
      }
      enriched.add(entry);
    }
    return enriched;
  }

  Future<void> recordPlayback({
    required int userId,
    required int novelId,
    required int chapterId,
    required String chapterTitle,
    required bool horizontal,
    int page = 0,
    int pageCount = 0,
    double progress = 0,
    String? novelTitle,
    String? coverUrl,
    DateTime? updatedAt,
  }) async {
    if (novelId <= 0 || chapterId <= 0) {
      return;
    }
    final list = await loadPlaybackHistory(userId);
    final existingIndex = list.indexWhere((entry) => entry.novelId == novelId);
    final existing = existingIndex >= 0 ? list[existingIndex] : null;
    final meta = await loadNovelMeta(userId, novelId);
    var resolvedTitle = (novelTitle ?? '').trim();
    if (resolvedTitle.isEmpty) {
      resolvedTitle = existing?.novelTitle ?? meta?.title ?? '';
    }
    var resolvedCover = (coverUrl ?? '').trim();
    if (resolvedCover.isEmpty) {
      resolvedCover = existing?.coverUrl ?? meta?.coverUrl ?? '';
    }
    final nextPage = horizontal ? page : 0;
    final nextPageCount = horizontal ? pageCount : 0;
    final entry = ReadingHistoryEntry(
      novelId: novelId,
      novelTitle: resolvedTitle,
      coverUrl: resolvedCover,
      chapterId: chapterId,
      chapterTitle: chapterTitle.trim(),
      page: nextPage,
      pageCount: nextPageCount,
      progress: progress.clamp(0.0, 1.0).toDouble(),
      horizontal: horizontal,
      updatedAt: updatedAt ?? _nextTimestamp(list.firstOrNull?.updatedAt),
    );
    final next = List<ReadingHistoryEntry>.of(list)
      ..removeWhere((item) => item.novelId == novelId)
      ..insert(0, entry);
    await _savePlaybackHistory(
      userId,
      next.take(playbackHistoryLimit).toList(),
    );
    if (resolvedTitle.isEmpty || resolvedCover.isEmpty) {
      unawaited(_ensureNovelMeta(userId, novelId, force: false));
    }
  }

  Future<void> removePlaybackHistory(int userId, int novelId) async {
    final list = await loadPlaybackHistory(userId);
    await _savePlaybackHistory(
      userId,
      list.where((entry) => entry.novelId != novelId).toList(),
    );
  }

  Future<void> clearPlaybackHistory(int userId) async {
    final prefs = await _prefs;
    final key = _playbackKey(userId);
    await prefs.remove(key);
    SyncEvents.instance.preferenceChanged(key);
    _readingChanges.add(null);
  }

  Future<NovelMeta?> loadNovelMeta(int userId, int novelId) async {
    final prefs = await _prefs;
    final raw = prefs.getString(_metaKey(userId, novelId));
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return NovelMeta.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // 元数据损坏时按没有处理，后续会重新获取。
    }
    return null;
  }

  Future<void> saveNovelMeta(
    int userId, {
    required int novelId,
    required String title,
    required String coverUrl,
  }) async {
    await _saveNovelMeta(
      userId,
      NovelMeta(
        novelId: novelId,
        title: title.trim(),
        coverUrl: coverUrl.trim(),
      ),
    );
  }

  Future<void> _saveNovelMeta(int userId, NovelMeta meta) async {
    if (meta.novelId <= 0 ||
        (meta.title.isEmpty && meta.coverUrl.isEmpty)) {
      return;
    }
    final prefs = await _prefs;
    await prefs.setString(
      _metaKey(userId, meta.novelId),
      jsonEncode(meta.toJson()),
    );
  }

  /// 没有书名/封面时，用详情接口补全；只对同一部作品请求一次。
  Future<void> _ensureNovelMeta(
    int userId,
    int novelId, {
    bool force = false,
  }) async {
    final key = '$userId:$novelId';
    if (!_metaFetches.add(key)) {
      return;
    }
    try {
      if (!force) {
        final existing = await loadNovelMeta(userId, novelId);
        if (existing != null &&
            existing.title.isNotEmpty &&
            existing.coverUrl.isNotEmpty) {
          return;
        }
      }
      if (!getIt.isRegistered<MasiroRepository>()) {
        return;
      }
      final detail = await getIt<MasiroRepository>().getNovelDetail(novelId);
      await _saveNovelMeta(
        userId,
        NovelMeta(
          novelId: novelId,
          title: detail.header.title.trim(),
          coverUrl: _coverUrl(detail.header.coverImg),
        ),
      );
      final prefs = await _prefs;
      final raw = prefs.getString(_readingKey(userId));
      if (raw == null || raw.isEmpty) {
        return;
      }
      final entries = _parseReadingHistory(raw);
      if (!entries.any((entry) => entry.novelId == novelId)) {
        return;
      }
      final updated = <ReadingHistoryEntry>[];
      for (final entry in entries) {
        if (entry.novelId != novelId) {
          updated.add(entry);
          continue;
        }
        updated.add(
          ReadingHistoryEntry(
            novelId: entry.novelId,
            novelTitle:
                entry.novelTitle.isEmpty ? detail.header.title.trim() : entry.novelTitle,
            coverUrl:
                entry.coverUrl.isEmpty ? _coverUrl(detail.header.coverImg) : entry.coverUrl,
            chapterId: entry.chapterId,
            chapterTitle: entry.chapterTitle,
            page: entry.page,
            pageCount: entry.pageCount,
            progress: entry.progress,
            horizontal: entry.horizontal,
            updatedAt: entry.updatedAt,
          ),
        );
      }
      await _saveReadingHistory(userId, updated);
    } catch (error) {
      if (getIt.isRegistered<Logger>()) {
        getIt<Logger>().w('load novel meta for history failed: $error');
      }
    } finally {
      _metaFetches.remove(key);
    }
  }

  Future<void> _saveOpenHistory(
    int userId,
    List<OpenHistoryEntry> entries,
  ) async {
    final limited = entries.take(openHistoryLimit).toList();
    final prefs = await _prefs;
    final key = _openKey(userId);
    await prefs.setString(
      key,
      jsonEncode(<Map<String, dynamic>>[
        for (final entry in limited) entry.toJson(),
      ]),
    );
    SyncEvents.instance.preferenceChanged(key);
  }

  Future<void> _saveReadingHistory(
    int userId,
    List<ReadingHistoryEntry> entries,
  ) async {
    final prefs = await _prefs;
    final key = _readingKey(userId);
    await prefs.setString(
      key,
      jsonEncode(<Map<String, dynamic>>[
        for (final entry in entries) entry.toJson(),
      ]),
    );
    SyncEvents.instance.preferenceChanged(key);
    _readingChanges.add(null);
  }

  Future<void> _savePlaybackHistory(
    int userId,
    List<ReadingHistoryEntry> entries,
  ) async {
    final prefs = await _prefs;
    final key = _playbackKey(userId);
    await prefs.setString(
      key,
      jsonEncode(<Map<String, dynamic>>[
        for (final entry in entries) entry.toJson(),
      ]),
    );
    SyncEvents.instance.preferenceChanged(key);
    _readingChanges.add(null);
  }

  static List<OpenHistoryEntry> _parseOpenHistory(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return <OpenHistoryEntry>[];
      }
      final entries = <OpenHistoryEntry>[];
      for (final item in decoded) {
        if (item is! Map) {
          continue;
        }
        final entry = OpenHistoryEntry.fromJson(
          Map<String, dynamic>.from(item),
        );
        if (entry != null) {
          entries.add(entry);
        }
      }
      entries.sort((a, b) => b.openedAt.compareTo(a.openedAt));
      return entries.take(openHistoryLimit).toList();
    } catch (_) {
      return <OpenHistoryEntry>[];
    }
  }

  static List<OpenHistoryEntry> _parseLegacyHistory(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return <OpenHistoryEntry>[];
      }
      final entries = <OpenHistoryEntry>[];
      for (final item in decoded) {
        if (item is! Map) {
          continue;
        }
        final novelId = _asInt(item['novelId']);
        if (novelId == null) {
          continue;
        }
        final rawReadAt = item['readAt'];
        entries.add(
          OpenHistoryEntry(
            kind: OpenHistoryKind.novel,
            id: '$novelId',
            novelId: novelId,
            title: '${item['title'] ?? '小说 $novelId'}',
            coverUrl: '${item['coverUrl'] ?? ''}',
            openedAt: rawReadAt is num
                ? DateTime.fromMillisecondsSinceEpoch(rawReadAt.toInt())
                : DateTime.fromMillisecondsSinceEpoch(0),
          ),
        );
      }
      return entries;
    } catch (_) {
      return <OpenHistoryEntry>[];
    }
  }

  static List<ReadingHistoryEntry> _parseReadingHistory(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return <ReadingHistoryEntry>[];
      }
      final entries = <ReadingHistoryEntry>[];
      for (final item in decoded) {
        if (item is! Map) {
          continue;
        }
        final entry = ReadingHistoryEntry.fromJson(
          Map<String, dynamic>.from(item),
        );
        if (entry != null) {
          entries.add(entry);
        }
      }
      entries.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return entries.take(readingHistoryLimit).toList();
    } catch (_) {
      return <ReadingHistoryEntry>[];
    }
  }

  static DateTime _nextTimestamp(DateTime? latest) {
    final now = DateTime.now();
    if (latest == null || now.isAfter(latest)) {
      return now;
    }
    return latest.add(const Duration(milliseconds: 1));
  }

}

int? _asInt(dynamic value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse('$value');
}

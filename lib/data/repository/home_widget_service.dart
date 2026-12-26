import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:image/image.dart' as img;
import 'package:logger/logger.dart';
import 'package:masiro/data/network/account_http_client.dart';
import 'package:masiro/data/repository/history_repository.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/notice_center.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/novel_blacklist_store.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/html_entities.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 桌面小组件数据：收藏（当前账号）、最近更新、最近阅读。
///
/// 每个快照最多 6 项，封面先经 Flutter 缓存并转成 256px PNG，再交给原生
/// 组件读取/复制。数据按当前登录账号生成；进入后台前和回到前台时都会刷新。
class HomeWidgetService {
  HomeWidgetService._();

  static final HomeWidgetService instance = HomeWidgetService._();

  static const MethodChannel _channel = MethodChannel(
    'com.qingnovel.masiro/widgets',
  );
  static const List<String> _kinds = <String>[
    'favorites',
    'updates',
    'reading',
    'forumFavorites',
    'postFavorites',
  ];
  static const String _coverDirName = 'reading_widget_covers';
  static const String _coverIndexName = 'reading_widget_cover_index.json';
  static const int _maxItems = 6;

  Timer? _debounce;
  bool _running = false;
  bool _dirty = false;
  String? _nativeCoverRoot;
  bool _legacyCoverCleanupDone = false;

  void scheduleUpdate({Duration delay = const Duration(seconds: 3)}) {
    if (isDesktop) {
      return;
    }
    _debounce?.cancel();
    _debounce = Timer(delay, () => unawaited(_run()));
  }

  Future<void> updateNow() async {
    if (isDesktop) {
      return;
    }
    _debounce?.cancel();
    await _run();
  }

  Future<void> _run() async {
    if (_running) {
      _dirty = true;
      return;
    }
    _running = true;
    do {
      _dirty = false;
      try {
        await _refresh();
      } catch (error) {
        _log('refresh widgets failed: $error');
      }
    } while (_dirty);
    _running = false;
  }

  Future<bool> _hasWidget(String kind) async {
    try {
      return await _channel.invokeMethod<bool>('hasWidgets', kind) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> _refresh() async {
    final installed = <String>[];
    for (final kind in _kinds) {
      if (await _hasWidget(kind)) {
        installed.add(kind);
      }
    }
    if (installed.isEmpty) {
      return;
    }

    final l10n = _localizations();
    final prefs = PreferencesRepository();
    final user = await getIt<UserRepository>().getCurrentUser();
    await NovelBlacklistStore.instance.ensureLoaded();
    if (user == null) {
      if (!await _isCurrentAccount(null)) {
        _dirty = true;
        return;
      }
      var allUpdated = true;
      for (final kind in installed) {
        final updated = await _sendSnapshot(
          kind,
          _snapshot(
            kind: kind,
            title: _widgetTitle(l10n, kind),
            emptyText: _widgetEmpty(l10n, kind),
            items: const <_WidgetItem>[],
            covers: const <String, String>{},
            accountId: null,
          ),
        );
        if (!updated) {
          allUpdated = false;
        }
      }
      if (allUpdated) {
        await _clearCoverCache();
      }
      return;
    }

    final userId = user.userId;
    final needFavorites =
        installed.contains('favorites') || installed.contains('updates');
    final needNotices = installed.contains('updates');
    final needReading = installed.contains('reading');
    final needForumFavorites = installed.contains('forumFavorites');
    final needPostFavorites = installed.contains('postFavorites');
    final accountDio = await createAccountDio(userId);
    final favorites = <_WidgetItem>[];
    final updates = <_WidgetItem>[];
    final reading = <_WidgetItem>[];
    final forumFavorites = <_WidgetItem>[];
    final postFavorites = <_WidgetItem>[];
    var favoriteNovels = const <Novel>[];
    var favoritesLoaded = false;

    if (needFavorites) {
      try {
        favoriteNovels =
            await getIt<MasiroRepository>().getFavorites(dio: accountDio);
        favoritesLoaded = true;
        for (final novel in favoriteNovels) {
          if (prefs.hideR17 && novel.r17) {
            continue;
          }
          if (NovelBlacklistStore.instance.contains(novel.id)) {
            continue;
          }
          favorites.add(
            _WidgetItem(
              id: '${novel.id}',
              type: 0,
              title: ZhConversion.convert(novel.title),
              progress: ZhConversion.convert(
                (novel.lastUpdated ?? '').trim().isEmpty
                    ? (novel.lastUpdatedTime ?? '')
                    : novel.lastUpdated!,
              ),
              coverUrl: _mediaUrl(novel.coverImg),
              sourceName: (novel.author ?? '').trim(),
              coverKey: '$userId|favorites|${novel.id}',
            ),
          );
          if (favorites.length >= _maxItems) {
            break;
          }
        }
      } catch (error) {
        _log('load favorites for widget failed: $error');
      }
    }

    if (needNotices) {
      try {
        final notices = await getIt<MasiroRepository>().getNovelNotices(
          userId: userId,
          dio: accountDio,
        );
        final favoriteById = <int, Novel>{
          for (final novel in favoriteNovels) novel.id: novel,
        };
        final sorted = List<NoticeItem>.from(notices)
          ..sort(_compareNoticeDesc);
        final seen = <int>{};
        for (final notice in sorted) {
          final novelId = notice.novelId;
          if (novelId <= 0 || !seen.add(novelId)) {
            continue;
          }
          if (NovelBlacklistStore.instance.contains(novelId)) {
            continue;
          }
          if (favoritesLoaded && !favoriteById.containsKey(novelId)) {
            continue;
          }
          final favorite = favoriteById[novelId];
          if (prefs.hideR17 && (favorite?.r17 ?? false)) {
            continue;
          }
          final novelTitle = (favorite?.title ?? notice.novelTitle).trim();
          updates.add(
            _WidgetItem(
              id: '$novelId',
              type: 0,
              title: ZhConversion.convert(novelTitle),
              progress: ZhConversion.convert(_noticeChapter(notice.content)),
              coverUrl: _mediaUrl(favorite?.coverImg ?? ''),
              sourceName: _formatWidgetTime(notice.createdAt),
              coverKey: '$userId|updates|$novelId',
            ),
          );
          if (updates.length >= _maxItems) {
            break;
          }
        }
      } catch (error) {
        _log('load updates for widget failed: $error');
      }
    }

    if (needForumFavorites || needPostFavorites) {
      try {
        final postCollection =
            await getIt<MasiroRepository>().getPostCollection();
        if (needForumFavorites) {
          for (final forum in postCollection.forums) {
            forumFavorites.add(
              _WidgetItem(
                id: '${forum.id}',
                type: 0,
                title: ZhConversion.convert(forum.title),
                progress: l10n.forum,
                coverUrl: _mediaUrl(forum.coverUrl),
                coverKey: '$userId|forumFavorites|${forum.id}',
              ),
            );
            if (forumFavorites.length >= _maxItems) {
              break;
            }
          }
        }
        if (needPostFavorites) {
          for (final post in postCollection.posts) {
            final firstImage = _firstImageFromHtml(post.contentHtml);
            final cover = firstImage.isNotEmpty
                ? firstImage
                : post.authorAvatar;
            postFavorites.add(
              _WidgetItem(
                id: '${post.id}',
                type: 0,
                title: ZhConversion.convert(post.title),
                progress: post.tag.isNotEmpty ? post.tag : l10n.forumPost,
                coverUrl: _mediaUrl(cover),
                sourceName: ZhConversion.convert(post.authorName),
                coverKey: '$userId|postFavorites|${post.id}',
              ),
            );
            if (postFavorites.length >= _maxItems) {
              break;
            }
          }
        }
      } catch (error) {
        _log('load forum/post collections for widget failed: $error');
      }
    }

    if (needReading) {
      try {
        final entries =
            await HistoryRepository().loadReadingHistory(userId);
        for (final entry in entries) {
          if (entry.chapterId <= 0) {
            continue;
          }
          if (NovelBlacklistStore.instance.contains(entry.novelId)) {
            continue;
          }
          final chapter = entry.chapterTitle.trim();
          final pageLabel = entry.horizontal
              ? (entry.pageCount > 0
                  ? l10n.historyPageOf(
                      entry.page > 0 ? entry.page : 1,
                      entry.pageCount,
                    )
                  : '')
              : (entry.progress > 0
                  ? l10n.historyScrollProgress(
                      (entry.progress * 100).round(),
                    )
                  : '');
          final title = entry.novelTitle.trim().isEmpty
              ? l10n.historyUntitledNovel(entry.novelId)
              : ZhConversion.convert(entry.novelTitle);
          final progress = <String>[
            if (chapter.isNotEmpty) ZhConversion.convert(chapter),
            if (pageLabel.isNotEmpty) pageLabel,
          ].join(' · ');
          final percent = entry.horizontal && entry.pageCount > 0
              ? ((entry.page > 0 ? entry.page : 1) / entry.pageCount * 100)
                  .round()
              : (entry.progress * 100).round();
          reading.add(
            _WidgetItem(
              id: '${entry.novelId}',
              type: entry.chapterId,
              title: title,
              progress: progress,
              compactProgress: pageLabel.isNotEmpty ? pageLabel : progress,
              coverUrl: _mediaUrl(entry.coverUrl),
              pageProgress: percent.clamp(0, 100).toInt(),
              coverKey: '$userId|reading|${entry.novelId}',
            ),
          );
          if (reading.length >= _maxItems) {
            break;
          }
        }
      } catch (error) {
        _log('load reading history for widget failed: $error');
      }
    }

    if (!await _isCurrentAccount(userId)) {
      _dirty = true;
      return;
    }

    final coverIndex = await _loadCoverIndex();
    final covers = <String, String>{};
    final allItems = <_WidgetItem>[
      ...favorites,
      ...updates,
      ...reading,
      ...forumFavorites,
      ...postFavorites,
    ];
    for (final item in allItems) {
      final path = await _cachedCoverPath(item, coverIndex);
      if (path != null) {
        covers[item.coverKey] = path;
      }
    }

    final byKind = <String, List<_WidgetItem>>{
      'favorites': favorites,
      'updates': updates,
      'reading': reading,
      'forumFavorites': forumFavorites,
      'postFavorites': postFavorites,
    };
    Map<String, dynamic> snapshotOf(String kind) {
      return _snapshot(
        kind: kind,
        title: _widgetTitle(l10n, kind),
        emptyText: _widgetEmpty(l10n, kind),
        items: byKind[kind]!,
        covers: covers,
        accountId: userId,
      );
    }

    var allUpdated = true;
    for (final kind in installed) {
      if (!await _isCurrentAccount(userId)) {
        _dirty = true;
        return;
      }
      if (!await _sendSnapshot(kind, snapshotOf(kind))) {
        allUpdated = false;
      }
    }

    // 封面逐个下载、逐个发布，避免鸿蒙切到桌面后 Flutter 进程被冻结，
    // 第一本封面还没发出去。地址补全或变更时，已有封面索引仍会被复用。
    for (final kind in installed) {
      for (final item in byKind[kind]!) {
        if (covers.containsKey(item.coverKey) || item.coverUrl.isEmpty) {
          continue;
        }
        if (!await _isCurrentAccount(userId)) {
          _dirty = true;
          return;
        }
        final path = await _ensureCoverFile(item.coverUrl);
        if (path == null) {
          continue;
        }
        covers[item.coverKey] = path;
        coverIndex[item.coverKey] = path;
        await _saveCoverIndex(coverIndex);
        if (!await _isCurrentAccount(userId)) {
          _dirty = true;
          return;
        }
        if (!await _sendSnapshot(kind, snapshotOf(kind))) {
          allUpdated = false;
        }
        _logInfo(
          'widget cover ready kind=$kind account=$userId id=${item.id}',
        );
      }
    }

    if (!await _isCurrentAccount(userId)) {
      _dirty = true;
      return;
    }
    final usedKeys = <String>{
      for (final item in allItems) item.coverKey,
    };
    coverIndex.removeWhere((key, _) => !usedKeys.contains(key));
    await _saveCoverIndex(coverIndex);
    if (allUpdated) {
      await _cleanupCoverFiles(covers.values.toSet());
    }
  }

  Future<bool> _isCurrentAccount(int? accountId) async {
    final current = await getIt<UserRepository>().getCurrentUser();
    return current?.userId == accountId;
  }

  Future<bool> _sendSnapshot(
    String kind,
    Map<String, dynamic> snapshot,
  ) async {
    try {
      await _channel.invokeMethod<void>('update', jsonEncode(snapshot));
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (error) {
      _log('update widget $kind failed: ${error.code}');
      return false;
    }
  }

  String _widgetTitle(AppLocalizations l10n, String kind) {
    return switch (kind) {
      'updates' => l10n.lastUpdated,
      'reading' => l10n.homeWidgetRecentReading,
      'forumFavorites' => l10n.homeWidgetForumFavorites,
      'postFavorites' => l10n.homeWidgetPostFavorites,
      _ => l10n.novelFavorites,
    };
  }

  String _widgetEmpty(AppLocalizations l10n, String kind) {
    return switch (kind) {
      'updates' => l10n.homeWidgetEmptyUpdates,
      'reading' => l10n.homeWidgetEmptyReading,
      'forumFavorites' => l10n.homeWidgetEmptyForumFavorites,
      'postFavorites' => l10n.homeWidgetEmptyPostFavorites,
      _ => l10n.homeWidgetEmptyFavorites,
    };
  }

  Map<String, dynamic> _snapshot({
    required String kind,
    required String title,
    required String emptyText,
    required List<_WidgetItem> items,
    required Map<String, String> covers,
    required int? accountId,
  }) {
    return <String, dynamic>{
      'kind': kind,
      'locked': false,
      'title': title,
      'emptyText': emptyText,
      'subtitle': '',
      'accountId': accountId,
      'items': <Map<String, dynamic>>[
        for (final item in items)
          <String, dynamic>{
            'id': item.id,
            'type': item.type,
            'title': item.title,
            'progress': item.progress,
            'compactProgress': item.compactProgress,
            'coverPath': covers[item.coverKey] ?? '',
            'sourceName': item.sourceName,
            'badge': '',
            'pageProgress': item.pageProgress,
          },
      ],
    };
  }

  Future<Directory> _coverDirectory() async {
    if (isOhos) {
      var root = _nativeCoverRoot;
      if (root == null) {
        try {
          root = await _channel.invokeMethod<String>('coverDirectory');
          if (root != null && root.isNotEmpty) {
            _nativeCoverRoot = root;
            _log('widget cover root: $root');
          }
        } on MissingPluginException {
          // 旧版鸿蒙宿主没有该方法，退回应用目录。
        } on PlatformException {
          // 原生目录不可用时退回应用目录。
        } catch (_) {
          // 平台通道暂时不可用时退回应用目录。
        }
      }
      if (root != null && root.isNotEmpty) {
        final dir = Directory(root);
        await dir.create(recursive: true);
        await _cleanupLegacyCoverDirectory(dir);
        return dir;
      }
    }
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, _coverDirName));
    await dir.create(recursive: true);
    return dir;
  }

  Future<void> _cleanupLegacyCoverDirectory(Directory current) async {
    if (_legacyCoverCleanupDone) {
      return;
    }
    _legacyCoverCleanupDone = true;
    try {
      final support = await getApplicationSupportDirectory();
      final legacy = Directory(p.join(support.path, _coverDirName));
      if (legacy.path == current.path || !await legacy.exists()) {
        return;
      }
      await legacy.delete(recursive: true);
    } catch (_) {
      // 旧封面清理失败不影响新目录使用。
    }
  }

  Future<File> _coverIndexFile() async {
    final support = await getApplicationSupportDirectory();
    return File(p.join(support.path, _coverIndexName));
  }

  Future<Map<String, String>> _loadCoverIndex() async {
    try {
      final file = await _coverIndexFile();
      if (!await file.exists()) {
        return <String, String>{};
      }
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) {
        return <String, String>{};
      }
      final prefix = '${(await _coverDirectory()).path}${Platform.pathSeparator}';
      final result = <String, String>{};
      for (final entry in decoded.entries) {
        final path = entry.value;
        if (path is! String || !path.startsWith(prefix)) {
          continue;
        }
        final name = path.substring(prefix.length);
        if (!RegExp(r'^[a-zA-Z0-9-]+\.png$').hasMatch(name) ||
            !File(path).existsSync()) {
          continue;
        }
        result['${entry.key}'] = path;
      }
      return result;
    } catch (error) {
      _log('load cover index failed: $error');
      return <String, String>{};
    }
  }

  Future<void> _saveCoverIndex(Map<String, String> index) async {
    try {
      final file = await _coverIndexFile();
      await file.writeAsString(jsonEncode(index), flush: true);
    } catch (error) {
      _log('save cover index failed: $error');
    }
  }

  Future<String?> _cachedCoverPath(
    _WidgetItem item,
    Map<String, String> index,
  ) async {
    final indexed = index[item.coverKey];
    if (indexed != null && File(indexed).existsSync()) {
      return indexed;
    }
    if (item.coverUrl.isEmpty) {
      return null;
    }
    try {
      final dir = await _coverDirectory();
      final hash = sha1.convert(utf8.encode(item.coverUrl)).toString();
      final target = File(p.join(dir.path, '$hash.png'));
      if (await target.exists()) {
        index[item.coverKey] = target.path;
        return target.path;
      }
    } catch (error) {
      _log('cover cache lookup failed: $error');
    }
    return null;
  }

  Future<String?> _ensureCoverFile(String url) async {
    try {
      final dir = await _coverDirectory();
      final hash = sha1.convert(utf8.encode(url)).toString();
      final target = File(p.join(dir.path, '$hash.png'));
      if (await target.exists()) {
        return target.path;
      }
      final source = await DefaultCacheManager().getSingleFile(url);
      final bytes = await source.readAsBytes();
      final png = await Isolate.run(() => _resizeCoverPng(bytes));
      if (png == null) {
        return null;
      }
      await target.writeAsBytes(png, flush: true);
      return target.path;
    } catch (error) {
      _log('cover fetch failed: $error');
      return null;
    }
  }

  Future<void> _cleanupCoverFiles(Set<String> used) async {
    try {
      final dir = await _coverDirectory();
      await for (final entity in dir.list()) {
        if (entity is! File ||
            !entity.path.toLowerCase().endsWith('.png') ||
            used.contains(entity.path)) {
          continue;
        }
        try {
          await entity.delete();
        } catch (_) {
          // 旧封面删除失败不影响当前快照。
        }
      }
    } catch (_) {
      // 忽略清理失败。
    }
  }

  Future<void> _clearCoverCache() async {
    try {
      final dir = await _coverDirectory();
      await for (final entity in dir.list()) {
        if (entity is File) {
          try {
            await entity.delete();
          } catch (_) {
            // 忽略单个文件清理失败。
          }
        }
      }
      final file = await _coverIndexFile();
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // 忽略清理失败。
    }
  }

  String _firstImageFromHtml(String html) {
    if (html.isEmpty) {
      return '';
    }
    final match = RegExp(
      r'''<img[^>]+src=["']([^"']+)["']''',
      caseSensitive: false,
    ).firstMatch(html);
    return match?.group(1)?.trim() ?? '';
  }

  static int _compareNoticeDesc(NoticeItem left, NoticeItem right) {
    final leftTime = left.createdAt;
    final rightTime = right.createdAt;
    if (leftTime != null && rightTime != null) {
      final compare = rightTime.compareTo(leftTime);
      if (compare != 0) {
        return compare;
      }
    } else if (leftTime != null) {
      return -1;
    } else if (rightTime != null) {
      return 1;
    }
    final leftId = int.tryParse(left.id) ?? 0;
    final rightId = int.tryParse(right.id) ?? 0;
    return rightId.compareTo(leftId);
  }

  static String _noticeChapter(String content) {
    final text = decodeHtmlEntities(content).trim();
    const marker = '最新话：';
    final index = text.indexOf(marker);
    if (index >= 0) {
      return text.substring(index + marker.length).trim();
    }
    return text;
  }

  static String _formatWidgetTime(DateTime? time) {
    if (time == null) {
      return '';
    }
    final local = time.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
  }

  static AppLocalizations _localizations() {
    try {
      return lookupAppLocalizations(PlatformDispatcher.instance.locale);
    } catch (_) {
      return lookupAppLocalizations(const Locale('zh'));
    }
  }

  static String _mediaUrl(String raw) {
    final value = raw.trim();
    if (value.isEmpty) {
      return '';
    }
    if (value.startsWith('http://') || value.startsWith('https://')) {
      return value;
    }
    return value.toUrl();
  }

  static void _log(String message) {
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().w(message);
    }
  }

  static void _logInfo(String message) {
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().i(message);
    }
  }
}

class _WidgetItem {
  const _WidgetItem({
    required this.id,
    required this.type,
    required this.title,
    required this.progress,
    required this.coverUrl,
    required this.coverKey,
    this.compactProgress = '',
    this.sourceName = '',
    this.pageProgress = -1,
  });

  final String id;
  final int type;
  final String title;
  final String progress;
  final String compactProgress;
  final String coverUrl;
  final String coverKey;
  final String sourceName;
  final int pageProgress;
}

Uint8List? _resizeCoverPng(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    return null;
  }
  const maxSize = 256;
  var width = decoded.width;
  var height = decoded.height;
  final longest = math.max(width, height);
  if (longest > maxSize) {
    if (width >= height) {
      width = maxSize;
      height = (decoded.height * maxSize / decoded.width).round();
    } else {
      height = maxSize;
      width = (decoded.width * maxSize / decoded.height).round();
    }
  }
  final resized = img.copyResize(
    decoded,
    width: width,
    height: height,
    interpolation: img.Interpolation.average,
  );
  return Uint8List.fromList(img.encodePng(resized));
}

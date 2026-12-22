import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:image/image.dart' as img;
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/history_repository.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 桌面小组件数据：收藏（当前账号）、最近更新、最近阅读。
///
/// 每个快照最多 6 项，封面先经 Flutter 缓存并转成 256px PNG，再交给原生
/// 组件读取/复制。数据只在 App 前台刷新，避免后台同时开很多网络请求。
class HomeWidgetService {
  HomeWidgetService._();

  static final HomeWidgetService instance = HomeWidgetService._();

  static const MethodChannel _channel = MethodChannel(
    'com.qingnovel.masiro/widgets',
  );
  static const List<String> _kinds = <String>['favorites', 'updates', 'reading'];
  static const String _coverDirName = 'reading_widget_covers';
  static const int _maxItems = 6;

  Timer? _debounce;
  bool _running = false;
  bool _dirty = false;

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
    final favorites = <_WidgetItem>[];
    final updates = <_WidgetItem>[];
    final reading = <_WidgetItem>[];

    try {
      final list = await getIt<MasiroRepository>().getFavorites();
      for (final novel in list) {
        if (prefs.hideR17 && novel.r17) {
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
          ),
        );
        if (favorites.length >= _maxItems) {
          break;
        }
      }
    } catch (error) {
      _log('load favorites for widget failed: $error');
    }

    try {
      final response = await getIt<MasiroRepository>().getRecentUpdates();
      final seen = <int>{};
      for (final group in response.groups) {
        for (final item in group) {
          if (!seen.add(item.novelId)) {
            continue;
          }
          updates.add(
            _WidgetItem(
              id: '${item.novelId}',
              type: 0,
              title: ZhConversion.convert(item.title),
              progress: ZhConversion.convert(item.chapterContent),
              coverUrl: _mediaUrl(item.coverImage),
              sourceName: item.updatedAt,
            ),
          );
          if (updates.length >= _maxItems) {
            break;
          }
        }
        if (updates.length >= _maxItems) {
          break;
        }
      }
    } catch (error) {
      _log('load updates for widget failed: $error');
    }

    if (user != null) {
      try {
        final entries =
            await HistoryRepository().loadReadingHistory(user.userId);
        for (final entry in entries) {
          if (entry.chapterId <= 0) {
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
              coverUrl: _mediaUrl(entry.coverUrl),
              pageProgress: percent.clamp(0, 100).toInt(),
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

    final all = <_WidgetItem>[...favorites, ...updates, ...reading];
    final covers = await _prepareCovers(all);
    final snapshots = <String, Map<String, dynamic>>{
      'favorites': _snapshot(
        kind: 'favorites',
        title: l10n.favorites,
        emptyText: l10n.homeWidgetEmptyFavorites,
        items: favorites,
        covers: covers,
      ),
      'updates': _snapshot(
        kind: 'updates',
        title: l10n.lastUpdated,
        emptyText: l10n.homeWidgetEmptyUpdates,
        items: updates,
        covers: covers,
      ),
      'reading': _snapshot(
        kind: 'reading',
        title: l10n.homeWidgetRecentReading,
        emptyText: l10n.homeWidgetEmptyReading,
        items: reading,
        covers: covers,
      ),
    };

    var allUpdated = true;
    for (final kind in _kinds) {
      try {
        await _channel.invokeMethod<void>(
          'update',
          jsonEncode(snapshots[kind]!),
        );
      } on MissingPluginException {
        allUpdated = false;
      } on PlatformException catch (error) {
        allUpdated = false;
        _log('update widget $kind failed: ${error.code}');
      }
    }
    if (allUpdated) {
      await _cleanupCovers(covers.values.toSet());
    }
  }

  Map<String, dynamic> _snapshot({
    required String kind,
    required String title,
    required String emptyText,
    required List<_WidgetItem> items,
    required Map<String, String> covers,
  }) {
    return <String, dynamic>{
      'kind': kind,
      'locked': false,
      'title': title,
      'emptyText': emptyText,
      'subtitle': '',
      'items': <Map<String, dynamic>>[
        for (final item in items)
          <String, dynamic>{
            'id': item.id,
            'type': item.type,
            'title': item.title,
            'progress': item.progress,
            'coverPath': covers[item.coverUrl] ?? '',
            'sourceName': item.sourceName,
            'badge': item.badge,
            'pageProgress': item.pageProgress,
          },
      ],
    };
  }

  Future<Map<String, String>> _prepareCovers(List<_WidgetItem> items) async {
    final urls = <String>{
      for (final item in items)
        if (item.coverUrl.isNotEmpty) item.coverUrl,
    };
    if (urls.isEmpty) {
      return const <String, String>{};
    }
    Directory dir;
    try {
      final support = await getApplicationSupportDirectory();
      dir = Directory(p.join(support.path, _coverDirName));
      await dir.create(recursive: true);
    } catch (error) {
      _log('cover directory failed: $error');
      return const <String, String>{};
    }
    final result = <String, String>{};
    for (final url in urls) {
      final hash = sha1.convert(utf8.encode(url)).toString();
      final target = File(p.join(dir.path, '$hash.png'));
      try {
        if (!await target.exists()) {
          final source = await DefaultCacheManager().getSingleFile(url);
          final bytes = await source.readAsBytes();
          final png = await Isolate.run(() => _resizeCoverPng(bytes));
          if (png == null) {
            continue;
          }
          await target.writeAsBytes(png, flush: true);
        }
        result[url] = target.path;
      } catch (error) {
        _log('cover fetch failed: $error');
      }
    }
    return result;
  }

  Future<void> _cleanupCovers(Set<String> used) async {
    try {
      final support = await getApplicationSupportDirectory();
      final dir = Directory(p.join(support.path, _coverDirName));
      if (!await dir.exists()) {
        return;
      }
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
}

class _WidgetItem {
  const _WidgetItem({
    required this.id,
    required this.type,
    required this.title,
    required this.progress,
    required this.coverUrl,
    this.sourceName = '',
    this.badge = '',
    this.pageProgress = -1,
  });

  final String id;
  final int type;
  final String title;
  final String progress;
  final String coverUrl;
  final String sourceName;
  final String badge;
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

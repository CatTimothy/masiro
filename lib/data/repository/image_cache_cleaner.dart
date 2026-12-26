import 'dart:async';

import 'package:masiro/data/repository/image_cache_usage.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/image_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 按“最后一次查看时间”清理图片缓存。
class ImageCacheCleaner {
  ImageCacheCleaner._();

  static const String _lastRunKey = 'image_cache_last_clean_v1';
  static const Duration startupDelay = Duration(seconds: 20);
  static const Duration minRunInterval = Duration(hours: 6);
  static bool _scheduled = false;

  static void scheduleStartup() {
    if (_scheduled) {
      return;
    }
    _scheduled = true;
    Timer(startupDelay, () {
      unawaited(runIfDue());
    });
  }

  static Future<void> runIfDue({bool force = false}) async {
    final prefs = PreferencesRepository();
    if (!prefs.autoCleanImageCache) {
      return;
    }
    try {
      final store = await SharedPreferences.getInstance();
      final last = store.getInt(_lastRunKey) ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (!force &&
          last > 0 &&
          now - last < minRunInterval.inMilliseconds) {
        return;
      }
      await run(
        maxAge: Duration(seconds: prefs.autoCleanImageCacheSeconds),
        includeAvatars: !prefs.keepAvatarCacheOnAutoClean,
      );
      await store.setInt(_lastRunKey, now);
    } catch (_) {
      // 清理失败不影响启动和正常图片显示。
    }
  }

  static Future<void> run({
    required Duration maxAge,
    bool includeAvatars = true,
  }) async {
    final cutoff = DateTime.now().subtract(maxAge);
    final kinds = <ImageCacheKind>[
      ImageCacheKind.other,
      if (includeAvatars) ImageCacheKind.avatar,
    ];
    for (final kind in kinds) {
      final usage = await ImageCacheUsageTracker.snapshot(kind: kind);
      final manager = imageCacheManagerFor(kind);
      final removed = <String>[];
      for (final entry in usage.entries) {
        if (entry.value >= cutoff.millisecondsSinceEpoch) {
          continue;
        }
        var deleted = false;
        try {
          await manager.removeFile(entry.key);
          deleted = true;
        } catch (_) {
          // 缓存里没有这个文件时继续。
        }
        if (deleted) {
          removed.add(entry.key);
        }
      }
      await ImageCacheUsageTracker.removeUrls(removed, kind: kind);
    }
  }

  /// 手动清除图片缓存时调用。
  static Future<void> clearUsage({
    ImageCacheKind? kind,
    bool clearRunMarker = true,
  }) async {
    await ImageCacheUsageTracker.clear(kind: kind);
    if (!clearRunMarker) {
      return;
    }
    try {
      final store = await SharedPreferences.getInstance();
      await store.remove(_lastRunKey);
    } catch (_) {
      // 忽略
    }
  }
}

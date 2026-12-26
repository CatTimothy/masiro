import 'dart:async';
import 'dart:convert';

import 'package:masiro/misc/image_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 记录每张远程图片最后一次被显示的 URL。
///
/// flutter_cache_manager 本身不保存阅读时间，因此自动清理必须依赖这里。
/// 头像和其他图片分两套记录，清理时可以只处理其中一类。
class ImageCacheUsageTracker {
  ImageCacheUsageTracker._();

  static const String key = 'image_cache_usage_v1';
  static const String avatarKey = 'image_cache_usage_avatar_v1';

  static final Map<ImageCacheKind, Map<String, int>> _usage =
      <ImageCacheKind, Map<String, int>>{
    ImageCacheKind.other: <String, int>{},
    ImageCacheKind.avatar: <String, int>{},
  };
  static final Set<ImageCacheKind> _loaded = <ImageCacheKind>{};
  static Timer? _flushTimer;
  static Future<void>? _flushFuture;

  static String _storageKey(ImageCacheKind kind) =>
      kind == ImageCacheKind.avatar ? avatarKey : key;

  static Future<void> _ensureLoaded(ImageCacheKind kind) async {
    if (_loaded.contains(kind)) {
      return;
    }
    _loaded.add(kind);
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey(kind));
      if (raw == null || raw.isEmpty) {
        return;
      }
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final target = _usage[kind]!;
        for (final entry in decoded.entries) {
          final value = entry.value;
          if (entry.key is String && value is num) {
            final url = entry.key.toString();
            final stored = value.toInt();
            final current = target[url];
            if (current == null || stored > current) {
              target[url] = stored;
            }
          }
        }
      }
    } catch (_) {
      // 损坏的使用时间记录不影响图片显示。
    }
  }

  static void _scheduleFlush() {
    _flushTimer ??= Timer(const Duration(seconds: 15), () {
      _flushTimer = null;
      unawaited(flush());
    });
  }

  /// 图片成功显示后调用；只在内存中更新，延迟批量写入。
  static void touch(
    String url, {
    ImageCacheKind kind = ImageCacheKind.other,
  }) {
    final key = url.trim();
    if (key.isEmpty) {
      return;
    }
    unawaited(_ensureLoaded(kind));
    _usage[kind]![key] = DateTime.now().millisecondsSinceEpoch;
    _scheduleFlush();
  }

  static Future<void> flush() async {
    if (_flushFuture != null) {
      return _flushFuture;
    }
    final future = () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        for (final kind in ImageCacheKind.values) {
          await _ensureLoaded(kind);
          await prefs.setString(
            _storageKey(kind),
            jsonEncode(_usage[kind]),
          );
        }
      } catch (_) {
        // 写入失败时下次继续尝试。
      }
    }();
    _flushFuture = future;
    try {
      await future;
    } finally {
      _flushFuture = null;
    }
  }

  static Future<Map<String, int>> snapshot({
    ImageCacheKind kind = ImageCacheKind.other,
  }) async {
    await _ensureLoaded(kind);
    return Map<String, int>.of(_usage[kind]!);
  }

  static Future<int> removeOlderThan(
    DateTime cutoff, {
    ImageCacheKind kind = ImageCacheKind.other,
  }) async {
    await _ensureLoaded(kind);
    final target = _usage[kind]!;
    final removed = <String>[];
    for (final entry in target.entries) {
      if (entry.value < cutoff.millisecondsSinceEpoch) {
        removed.add(entry.key);
      }
    }
    for (final url in removed) {
      target.remove(url);
    }
    if (removed.isNotEmpty) {
      await flush();
    }
    return removed.length;
  }

  static Future<void> removeUrls(
    Iterable<String> urls, {
    ImageCacheKind kind = ImageCacheKind.other,
  }) async {
    await _ensureLoaded(kind);
    final target = _usage[kind]!;
    var changed = false;
    for (final url in urls) {
      changed = target.remove(url) != null || changed;
    }
    if (changed) {
      await flush();
    }
  }

  static Future<void> clear({ImageCacheKind? kind}) async {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (kind == null) {
      for (final target in _usage.values) {
        target.clear();
      }
      _loaded.clear();
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(key);
        await prefs.remove(avatarKey);
      } catch (_) {
        // 忽略
      }
      return;
    }
    await _ensureLoaded(kind);
    _usage[kind]!.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey(kind));
    } catch (_) {
      // 忽略
    }
  }
}

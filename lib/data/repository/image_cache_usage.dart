import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 记录每张远程图片最后一次被显示的 URL。
///
/// flutter_cache_manager 本身不保存阅读时间，因此自动清理必须依赖这里。
class ImageCacheUsageTracker {
  ImageCacheUsageTracker._();

  static const String key = 'image_cache_usage_v1';
  static final Map<String, int> _usage = <String, int>{};
  static bool _loaded = false;
  static Timer? _flushTimer;
  static Future<void>? _flushFuture;

  static Future<void> _ensureLoaded() async {
    if (_loaded) {
      return;
    }
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) {
        return;
      }
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        for (final entry in decoded.entries) {
          final value = entry.value;
          if (entry.key is String && value is num) {
            final key = entry.key.toString();
            final stored = value.toInt();
            final current = _usage[key];
            if (current == null || stored > current) {
              _usage[key] = stored;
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
  static void touch(String url) {
    final key = url.trim();
    if (key.isEmpty) {
      return;
    }
    unawaited(_ensureLoaded());
    _usage[key] = DateTime.now().millisecondsSinceEpoch;
    _scheduleFlush();
  }

  static Future<void> flush() async {
    if (_flushFuture != null) {
      return _flushFuture;
    }
    final future = () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(key, jsonEncode(_usage));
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

  static Future<Map<String, int>> snapshot() async {
    await _ensureLoaded();
    return Map<String, int>.of(_usage);
  }

  static Future<int> removeOlderThan(DateTime cutoff) async {
    await _ensureLoaded();
    final removed = <String>[];
    for (final entry in _usage.entries) {
      if (entry.value < cutoff.millisecondsSinceEpoch) {
        removed.add(entry.key);
      }
    }
    for (final url in removed) {
      _usage.remove(url);
    }
    if (removed.isNotEmpty) {
      await flush();
    }
    return removed.length;
  }

  static Future<void> removeUrls(Iterable<String> urls) async {
    await _ensureLoaded();
    var changed = false;
    for (final url in urls) {
      changed = _usage.remove(url) != null || changed;
    }
    if (changed) {
      await flush();
    }
  }

  static Future<void> clear() async {
    _usage.clear();
    _flushTimer?.cancel();
    _flushTimer = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } catch (_) {
      // 忽略
    }
  }
}

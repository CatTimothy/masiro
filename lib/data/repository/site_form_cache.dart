import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 站点表单 HTML 的本机缓存。
///
/// 阅读设置的在线页、申请/拍卖新增表单都共用；按账号隔离。
/// 缓存仅用于首屏快速显示，后台仍会重新请求最新表单。
class SiteFormCacheStore {
  const SiteFormCacheStore();

  static const String keyPrefix = 'site_form_cache_v1_';
  static final Map<String, String> _memory = <String, String>{};

  static String keyFor(int accountId) => '$keyPrefix$accountId';

  static String _memoryKey(int accountId, String url) => '$accountId|$url';

  Future<String?> load(int accountId, String url) async {
    if (accountId <= 0 || url.isEmpty) {
      return null;
    }
    final memoryKey = _memoryKey(accountId, url);
    final cached = _memory[memoryKey];
    if (cached != null) {
      return cached;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(keyFor(accountId));
      if (raw == null || raw.isEmpty) {
        return null;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return null;
      }
      final html = decoded[url];
      if (html is String && html.isNotEmpty) {
        _memory[memoryKey] = html;
        return html;
      }
    } catch (_) {
      // 损坏的缓存忽略，下一次请求会重新写入。
    }
    return null;
  }

  Future<void> save(int accountId, String url, String html) async {
    if (accountId <= 0 || url.isEmpty || html.isEmpty) {
      return;
    }
    _memory[_memoryKey(accountId, url)] = html;
    try {
      final prefs = await SharedPreferences.getInstance();
      final map = <String, String>{};
      final raw = prefs.getString(keyFor(accountId));
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            if (entry.key is String && entry.value is String) {
              map[entry.key.toString()] = entry.value.toString();
            }
          }
        }
      }
      map[url] = html;
      await prefs.setString(keyFor(accountId), jsonEncode(map));
    } catch (_) {
      // 写缓存失败不影响当前页面。
    }
  }
}

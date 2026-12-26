import 'dart:convert';

import 'package:masiro/data/repository/model/novel.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 收藏页的按账号快照。仅在本地保存，不参与 WebDAV 同步。
class FavoritesPageCacheStore {
  const FavoritesPageCacheStore();

  static const String keyPrefix = 'favorites_page_cache_v1_';

  static String keyFor(int accountId) => '$keyPrefix$accountId';

  Future<List<Novel>?> load(int accountId) async {
    if (accountId <= 0) {
      return null;
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(keyFor(accountId));
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return null;
      }
      return <Novel>[
        for (final value in decoded)
          if (value is Map)
            Novel.fromCacheJson(Map<String, dynamic>.from(value)),
      ];
    } catch (_) {
      return null;
    }
  }

  Future<void> save(int accountId, List<Novel> novels) async {
    if (accountId <= 0) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      keyFor(accountId),
      jsonEncode([for (final novel in novels) novel.toCacheJson()]),
    );
  }
}

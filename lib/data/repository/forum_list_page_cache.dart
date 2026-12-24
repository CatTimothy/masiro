import 'dart:convert';

import 'package:masiro/data/network/forum_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 论坛底栏列表第一页的按账号快照，不参与 WebDAV 同步。
class ForumListPageCacheStore {
  const ForumListPageCacheStore();

  static const String keyPrefix = 'forum_list_page_cache_v1_';

  static String keyFor(int accountId) => '$keyPrefix$accountId';

  Future<ForumListPage?> load(int accountId) async {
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
      if (decoded is! Map) {
        return null;
      }
      return ForumListPage.fromCacheJson(
        Map<String, dynamic>.from(decoded),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> save(int accountId, ForumListPage page) async {
    if (accountId <= 0) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      keyFor(accountId),
      jsonEncode(page.toCacheJson()),
    );
  }
}

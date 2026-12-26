import 'dart:convert';

import 'package:masiro/data/network/post_collection_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 论坛收藏页两个子标签的按账号快照，不参与 WebDAV 同步。
class PostCollectionCacheStore {
  const PostCollectionCacheStore();

  static const String keyPrefix = 'post_collection_cache_v1_';

  static String keyFor(int accountId) => '$keyPrefix$accountId';

  Future<PostCollectionData?> load(int accountId) async {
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
      return PostCollectionData.fromCacheJson(
        Map<String, dynamic>.from(decoded),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> save(int accountId, PostCollectionData data) async {
    if (accountId <= 0) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(keyFor(accountId), jsonEncode(data.toCacheJson()));
  }
}

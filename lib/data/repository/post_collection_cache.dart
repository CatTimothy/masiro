import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:masiro/data/network/post_collection_parser.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 论坛/帖子收藏数据变化时自增，已挂载的收藏页据此刷新。
final ValueNotifier<int> forumCollectionRevision = ValueNotifier<int>(0);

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

  Future<void> clear(int accountId) async {
    if (accountId <= 0) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(keyFor(accountId));
  }
}

/// 收藏/取消收藏论坛后清掉当前账号的论坛收藏缓存，并通知已打开的收藏页。
Future<void> invalidateForumCollectionCache() async {
  try {
    final account = await getIt<UserRepository>().getCurrentUser();
    if (account != null) {
      await const PostCollectionCacheStore().clear(account.userId);
    }
  } catch (_) {
    // 缓存清理失败不能阻止收藏操作；下次打开收藏页会重新拉取。
  }
  forumCollectionRevision.value++;
}

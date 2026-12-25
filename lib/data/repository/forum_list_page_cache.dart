import 'dart:convert';

import 'package:masiro/data/network/forum_list_merge.dart';
import 'package:masiro/data/network/forum_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 论坛底栏列表的按账号快照，不参与 WebDAV 同步。
///
/// v1 只保存第一页；v2 保存全部页，同时兼容读取旧快照。
class ForumListPageCacheStore {
  const ForumListPageCacheStore();

  static const String keyPrefix = 'forum_list_page_cache_v1_';
  static const String keyPrefixV2 = 'forum_list_page_cache_v2_';

  static String keyFor(int accountId) => '$keyPrefix$accountId';
  static String keyForV2(int accountId) => '$keyPrefixV2$accountId';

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

  /// 读取全部页；v2 缺失时回退到旧版第一页快照。
  Future<List<ForumListPage>?> loadAll(int accountId) async {
    if (accountId <= 0) {
      return null;
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(keyForV2(accountId));
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final pagesRaw = decoded['pages'];
          if (pagesRaw is List) {
            final pages = <ForumListPage>[
              for (final value in pagesRaw)
                if (value is Map)
                  ForumListPage.fromCacheJson(
                    Map<String, dynamic>.from(value),
                  ),
            ]..sort((a, b) => a.page.compareTo(b.page));
            if (pages.isNotEmpty) {
              return dedupeForumListPages(pages);
            }
          }
        }
      } catch (_) {
        // 损坏的 v2 回退到旧版第一页
      }
    }
    final legacy = await load(accountId);
    return legacy == null ? null : [legacy];
  }

  Future<void> saveAll(int accountId, List<ForumListPage> pages) async {
    if (accountId <= 0 || pages.isEmpty) {
      return;
    }
    final sorted = dedupeForumListPages(pages);
    final totalPages = sorted.last.totalPages;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      keyForV2(accountId),
      jsonEncode(<String, Object?>{
        'totalPages': totalPages,
        'pages': [for (final page in sorted) page.toCacheJson()],
      }),
    );
  }
}

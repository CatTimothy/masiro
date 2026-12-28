import 'dart:convert';

import 'package:masiro/data/repository/model/notice_center.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A cached system/reply listing. Novel updates use [NovelNoticeStore].
class NoticeCenterCacheSnapshot {
  final List<NoticeItem> items;
  final int page;
  final bool hasMore;
  final int serverUnread;

  const NoticeCenterCacheSnapshot({
    required this.items,
    required this.page,
    required this.hasMore,
    required this.serverUnread,
  });
}

/// Device-local cache for the message-center system/reply tabs.
///
/// This is intentionally not synced through WebDAV or included in backups.
class NoticeCenterCacheStore {
  const NoticeCenterCacheStore();

  static const String prefix = 'notice_center_cache_v1_';

  String _key(int userId, NoticeTab tab) => '$prefix${userId}_${tab.name}';

  Future<NoticeCenterCacheSnapshot?> load(
    int userId,
    NoticeTab tab,
  ) async {
    if (userId <= 0 || tab == NoticeTab.novelUpdate) {
      return null;
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(userId, tab));
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return null;
      }
      final rawItems = decoded['items'];
      if (rawItems is! List) {
        return null;
      }
      final items = <NoticeItem>[
        for (final entry in rawItems)
          if (entry is Map) _itemFromJson(entry),
      ];
      return NoticeCenterCacheSnapshot(
        items: items,
        page: (decoded['page'] as num?)?.toInt() ?? 0,
        hasMore: decoded['hasMore'] == true,
        serverUnread: (decoded['serverUnread'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> save(
    int userId,
    NoticeTab tab,
    NoticeCenterCacheSnapshot snapshot,
  ) async {
    if (userId <= 0 || tab == NoticeTab.novelUpdate) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(userId, tab),
      jsonEncode(<String, dynamic>{
        'items': [for (final item in snapshot.items) _itemToJson(item)],
        'page': snapshot.page,
        'hasMore': snapshot.hasMore,
        'serverUnread': snapshot.serverUnread,
      }),
    );
  }

  static Map<String, dynamic> _itemToJson(NoticeItem item) => {
        'id': item.id,
        'tab': item.tab.name,
        'title': item.title,
        'content': item.content,
        'createdAt': item.createdAt?.toIso8601String(),
        'avatar': item.avatar,
        'userName': item.userName,
        'userId': item.userId,
        'targetUrl': item.targetUrl,
        'contextText': item.contextText,
        'novelId': item.novelId,
        'novelTitle': item.novelTitle,
        'isRead': item.isRead,
      };

  static NoticeItem _itemFromJson(Map<dynamic, dynamic> json) {
    final tabName = '${json['tab'] ?? 'system'}';
    final tab = NoticeTab.values.firstWhere(
      (value) => value.name == tabName,
      orElse: () => NoticeTab.system,
    );
    return NoticeItem(
      id: '${json['id'] ?? ''}',
      tab: tab,
      title: '${json['title'] ?? ''}',
      content: '${json['content'] ?? ''}',
      createdAt: DateTime.tryParse('${json['createdAt'] ?? ''}'),
      avatar: '${json['avatar'] ?? ''}',
      userName: '${json['userName'] ?? ''}',
      userId: (json['userId'] as num?)?.toInt() ?? 0,
      targetUrl: '${json['targetUrl'] ?? ''}',
      contextText: '${json['contextText'] ?? ''}',
      novelId: (json['novelId'] as num?)?.toInt() ?? 0,
      novelTitle: '${json['novelTitle'] ?? ''}',
      isRead: json['isRead'] == true,
    );
  }
}

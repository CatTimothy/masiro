import 'dart:convert';

import 'package:masiro/data/repository/model/notice_center.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 小说更新消息在本机的历史缓存。
///
/// 站点把关注小说的更新历史放在浏览器的 localStorage 里，而 `novelUpdateList`
/// 每次只返回最近一批全站更新。这里按账号保存同样的历史，避免每次进消息页都
/// 只剩服务端当前这一小段。缓存是设备本地的，不参与 WebDAV 同步。
class NovelNoticeStore {
  static const int maxItems = 1000;
  static const String cachePrefix = 'novel_notice_cache_v1_';
  static const String backfillPrefix = 'novel_notice_backfill_v1_';

  static final NovelNoticeStore instance = NovelNoticeStore._();

  NovelNoticeStore._();

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  String _cacheKey(int userId) => '$cachePrefix$userId';
  String _backfillKey(int userId) => '$backfillPrefix$userId';

  Future<List<NoticeItem>> load(int userId) async {
    final prefs = await _prefs;
    final raw = prefs.getString(_cacheKey(userId));
    if (raw == null || raw.isEmpty) {
      return <NoticeItem>[];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return <NoticeItem>[];
      }
      final items = <NoticeItem>[];
      for (final entry in decoded) {
        if (entry is! Map) {
          continue;
        }
        final item = _fromJson(entry);
        if (item != null) {
          items.add(item);
        }
      }
      sortItems(items);
      return items.take(maxItems).toList();
    } catch (_) {
      return <NoticeItem>[];
    }
  }

  Future<void> save(int userId, List<NoticeItem> items) async {
    final copy = List<NoticeItem>.from(items);
    sortItems(copy);
    final trimmed = copy.take(maxItems).toList();
    final prefs = await _prefs;
    await prefs.setString(
      _cacheKey(userId),
      jsonEncode(trimmed.map(_toJson).toList()),
    );
  }

  Future<Set<int>> loadBackfilledNovelIds(int userId) async {
    final prefs = await _prefs;
    final raw = prefs.getString(_backfillKey(userId));
    if (raw == null || raw.isEmpty) {
      return <int>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return <int>{};
      }
      return {
        for (final value in decoded)
          if (value is int) value,
      };
    } catch (_) {
      return <int>{};
    }
  }

  Future<void> saveBackfilledNovelIds(int userId, Set<int> novelIds) async {
    final prefs = await _prefs;
    final sorted = novelIds.toList()..sort();
    await prefs.setString(_backfillKey(userId), jsonEncode(sorted));
  }

  static void sortItems(List<NoticeItem> items) {
    items.sort((a, b) {
      final left = a.createdAt;
      final right = b.createdAt;
      if (left != null && right != null) {
        final compare = right.compareTo(left);
        if (compare != 0) {
          return compare;
        }
      } else if (left != null) {
        return -1;
      } else if (right != null) {
        return 1;
      }
      final leftId = int.tryParse(a.id) ?? 0;
      final rightId = int.tryParse(b.id) ?? 0;
      return rightId.compareTo(leftId);
    });
  }

  Map<String, dynamic> _toJson(NoticeItem item) => {
        'id': item.id,
        'title': item.title,
        'content': item.content,
        'createdAt': item.createdAt?.toIso8601String(),
        'targetUrl': item.targetUrl,
        'novelId': item.novelId,
        'novelTitle': item.novelTitle,
        'isRead': item.isRead,
      };

  NoticeItem? _fromJson(Map<dynamic, dynamic> json) {
    final id = '${json['id'] ?? ''}';
    if (id.isEmpty) {
      return null;
    }
    final createdAtRaw = json['createdAt'];
    DateTime? createdAt;
    if (createdAtRaw is String && createdAtRaw.isNotEmpty) {
      createdAt = DateTime.tryParse(createdAtRaw);
    }
    return NoticeItem(
      id: id,
      tab: NoticeTab.novelUpdate,
      title: '${json['title'] ?? ''}',
      content: '${json['content'] ?? ''}',
      createdAt: createdAt,
      avatar: '',
      userName: '',
      userId: 0,
      targetUrl: '${json['targetUrl'] ?? ''}',
      contextText: '',
      novelId: json['novelId'] is int ? json['novelId'] as int : 0,
      novelTitle: '${json['novelTitle'] ?? ''}',
      isRead: json['isRead'] == true,
    );
  }
}

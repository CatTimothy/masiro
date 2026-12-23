import 'dart:convert';

import 'package:masiro/data/repository/model/notice_center.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 系统消息/回复在本机的未读状态。
///
/// 站点接口只稳定提供未读总数，没有逐条已读字段。这里以服务端未读数为
/// 首次种子，之后由本机打开记录维护；它只影响本机消息中心筛选，不参与
/// WebDAV 同步。
class NoticeUnreadState {
  const NoticeUnreadState({
    this.unreadIds = const <String>{},
    this.seenIds = const <String>{},
    this.lastServerUnread = 0,
    this.seeded = false,
  });

  final Set<String> unreadIds;
  final Set<String> seenIds;
  final int lastServerUnread;
  final bool seeded;

  NoticeUnreadState copyWith({
    Set<String>? unreadIds,
    Set<String>? seenIds,
    int? lastServerUnread,
    bool? seeded,
  }) {
    return NoticeUnreadState(
      unreadIds: unreadIds ?? this.unreadIds,
      seenIds: seenIds ?? this.seenIds,
      lastServerUnread: lastServerUnread ?? this.lastServerUnread,
      seeded: seeded ?? this.seeded,
    );
  }
}

class NoticeUnreadStore {
  const NoticeUnreadStore();

  static const String prefix = 'notice_unread_state_v1_';

  String _key(int userId, NoticeTab tab) => '$prefix${userId}_${tab.name}';

  Future<NoticeUnreadState> load(int userId, NoticeTab tab) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(userId, tab));
    if (raw == null || raw.isEmpty) {
      return const NoticeUnreadState();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return const NoticeUnreadState();
      }
      return NoticeUnreadState(
        unreadIds: _stringSet(decoded['unread']),
        seenIds: _stringSet(decoded['seen']),
        lastServerUnread: (decoded['server'] as num?)?.toInt() ?? 0,
        seeded: decoded['seeded'] == true,
      );
    } catch (_) {
      return const NoticeUnreadState();
    }
  }

  Future<void> save(int userId, NoticeTab tab, NoticeUnreadState state) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(userId, tab),
      jsonEncode(<String, dynamic>{
        'unread': state.unreadIds.toList(growable: false),
        'seen': state.seenIds.toList(growable: false),
        'server': state.lastServerUnread,
        'seeded': state.seeded,
      }),
    );
  }

  static Set<String> _stringSet(Object? value) {
    if (value is! List) {
      return <String>{};
    }
    return <String>{
      for (final item in value)
        if (item is String && item.isNotEmpty) item,
    };
  }
}

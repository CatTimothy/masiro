import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:masiro/data/database/dao/user_dao.dart';
import 'package:masiro/data/sync/sync_events.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/account_session_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NovelBlacklistEntry {
  const NovelBlacklistEntry({
    required this.novelId,
    required this.title,
    required this.coverUrl,
    required this.author,
    required this.blockedAt,
    required this.updatedAt,
    this.deleted = false,
  });

  final int novelId;
  final String title;
  final String coverUrl;
  final String author;
  final int blockedAt;
  final int updatedAt;
  final bool deleted;

  NovelBlacklistEntry copyWith({
    bool? deleted,
    int? updatedAt,
  }) {
    return NovelBlacklistEntry(
      novelId: novelId,
      title: title,
      coverUrl: coverUrl,
      author: author,
      blockedAt: blockedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deleted: deleted ?? this.deleted,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'novelId': novelId,
        'title': title,
        'coverUrl': coverUrl,
        'author': author,
        'blockedAt': blockedAt,
        'updatedAt': updatedAt,
        'deleted': deleted,
      };

  static NovelBlacklistEntry? fromJson(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final novelId = _int(raw['novelId']);
    if (novelId == null || novelId <= 0) {
      return null;
    }
    return NovelBlacklistEntry(
      novelId: novelId,
      title: '${raw['title'] ?? ''}',
      coverUrl: '${raw['coverUrl'] ?? ''}',
      author: '${raw['author'] ?? ''}',
      blockedAt: _int(raw['blockedAt']) ?? 0,
      updatedAt: _int(raw['updatedAt']) ?? 0,
      deleted: raw['deleted'] == true,
    );
  }
}

/// 当前账号的小说黑名单。按账号隔离，保留取消屏蔽的墓碑用于多设备合并。
class NovelBlacklistStore extends ChangeNotifier {
  NovelBlacklistStore._() {
    accountSessionRevision.addListener(_onAccountChanged);
    SyncEvents.instance.applied.listen((_) => unawaited(_onSyncApplied()));
  }

  static final NovelBlacklistStore instance = NovelBlacklistStore._();
  static const String keyPrefix = 'novel_blacklist_v1_';

  static String keyFor(int userId) => '$keyPrefix$userId';

  final _entries = <int, NovelBlacklistEntry>{};
  bool _loaded = false;
  int? _ownerUserId;
  Future<void>? _loading;

  bool get isLoaded => _loaded;
  int? get ownerUserId => _ownerUserId;

  /// 当前账号未删除的黑名单，按屏蔽时间倒序。
  List<NovelBlacklistEntry> get entries {
    final list = _entries.values.where((entry) => !entry.deleted).toList();
    list.sort((a, b) => b.blockedAt.compareTo(a.blockedAt));
    return list;
  }

  bool contains(int novelId) =>
      _entries[novelId] != null && !_entries[novelId]!.deleted;

  NovelBlacklistEntry? entryFor(int novelId) {
    final entry = _entries[novelId];
    return entry == null || entry.deleted ? null : entry;
  }

  Future<void> _syncOwner() async {
    final userId = (await getIt<UserDao>().getCurrentUser())?.userId;
    if (_ownerUserId == userId) {
      return;
    }
    _ownerUserId = userId;
    _loaded = false;
    _entries.clear();
  }

  Future<void> ensureLoaded() {
    if (_loaded) {
      return Future<void>.value();
    }
    final running = _loading;
    if (running != null) {
      return running;
    }
    final future = _load();
    _loading = future;
    return future.whenComplete(() {
      if (identical(_loading, future)) {
        _loading = null;
      }
    });
  }

  Future<void> _load() async {
    await _syncOwner();
    final userId = _ownerUserId;
    if (userId == null) {
      _loaded = true;
      notifyListeners();
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(keyFor(userId));
    final parsed = <int, NovelBlacklistEntry>{};
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            final entry = NovelBlacklistEntry.fromJson(item);
            if (entry != null) {
              parsed[entry.novelId] = entry;
            }
          }
        }
      } catch (_) {
        // 损坏的黑名单不能阻塞启动，按空列表处理并等待下一次写入修复。
      }
    }
    if (_ownerUserId != userId) {
      return;
    }
    _entries
      ..clear()
      ..addAll(parsed);
    _loaded = true;
    notifyListeners();
  }

  /// 给后台消息轮询使用：不依赖当前账号，读取指定账号的黑名单 ID。
  static Future<Set<int>> blockedIdsForUser(int userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(keyFor(userId));
      if (raw == null || raw.isEmpty) {
        return const <int>{};
      }
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return const <int>{};
      }
      final ids = <int>{};
      for (final item in decoded) {
        final entry = NovelBlacklistEntry.fromJson(item);
        if (entry != null && !entry.deleted) {
          ids.add(entry.novelId);
        }
      }
      return ids;
    } catch (_) {
      return const <int>{};
    }
  }

  Future<void> _onSyncApplied() async {
    if (!_loaded) {
      return;
    }
    final oldOwner = _ownerUserId;
    await _syncOwner();
    if (oldOwner != _ownerUserId) {
      notifyListeners();
      return;
    }
    _loaded = false;
    await ensureLoaded();
  }

  void _onAccountChanged() {
    _ownerUserId = null;
    _loaded = false;
    _entries.clear();
    notifyListeners();
    if (hasListeners) {
      unawaited(ensureLoaded());
    }
  }

  Future<bool> block({
    required int novelId,
    required String title,
    String coverUrl = '',
    String author = '',
  }) async {
    if (novelId <= 0) {
      return false;
    }
    await ensureLoaded();
    if (_ownerUserId == null) {
      return false;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final old = _entries[novelId];
    _entries[novelId] = NovelBlacklistEntry(
      novelId: novelId,
      title: title.isEmpty ? (old?.title ?? '') : title,
      coverUrl: coverUrl.isEmpty ? (old?.coverUrl ?? '') : coverUrl,
      author: author.isEmpty ? (old?.author ?? '') : author,
      blockedAt: now,
      updatedAt: now,
    );
    await _persist();
    notifyListeners();
    return true;
  }

  Future<NovelBlacklistEntry?> unblock(int novelId) async {
    await ensureLoaded();
    final old = _entries[novelId];
    if (old == null || old.deleted || _ownerUserId == null) {
      return null;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    _entries[novelId] = old.copyWith(deleted: true, updatedAt: now);
    await _persist();
    notifyListeners();
    return old;
  }

  Future<List<NovelBlacklistEntry>> unblockMany(Iterable<int> novelIds) async {
    await ensureLoaded();
    if (_ownerUserId == null) {
      return const [];
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final removed = <NovelBlacklistEntry>[];
    for (final id in novelIds) {
      final old = _entries[id];
      if (old == null || old.deleted) {
        continue;
      }
      _entries[id] = old.copyWith(deleted: true, updatedAt: now);
      removed.add(old);
    }
    if (removed.isEmpty) {
      return const [];
    }
    await _persist();
    notifyListeners();
    return removed;
  }

  Future<void> restore(Iterable<NovelBlacklistEntry> entries) async {
    if (entries.isEmpty) {
      return;
    }
    await ensureLoaded();
    if (_ownerUserId == null) {
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final entry in entries) {
      _entries[entry.novelId] = entry.copyWith(deleted: false, updatedAt: now);
    }
    await _persist();
    notifyListeners();
  }

  Future<void> _persist() async {
    final userId = _ownerUserId;
    if (userId == null) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final key = keyFor(userId);
    final list = _entries.values.toList()
      ..sort((a, b) => a.novelId.compareTo(b.novelId));
    final payload = jsonEncode(
      list.map((entry) => entry.toJson()).toList(),
    );
    await prefs.setString(key, payload);
    SyncEvents.instance.preferenceChanged(key);
  }

  /// 多设备合并：同一 novelId 取 updatedAt 更新的那条。
  ///
  /// 两边都没有更新时，如果一条是墓碑，优先保留墓碑，避免已取消屏蔽复活。
  static String mergeRaw(String? localRaw, String? remoteRaw) {
    final merged = <int, NovelBlacklistEntry>{};
    for (final source in <String?>[localRaw, remoteRaw]) {
      if (source == null || source.isEmpty) {
        continue;
      }
      try {
        final decoded = jsonDecode(source);
        if (decoded is! List) {
          continue;
        }
        for (final item in decoded) {
          final entry = NovelBlacklistEntry.fromJson(item);
          if (entry == null) {
            continue;
          }
          final old = merged[entry.novelId];
          if (old == null) {
            merged[entry.novelId] = entry;
            continue;
          }
          if (entry.updatedAt > old.updatedAt ||
              (entry.updatedAt == old.updatedAt &&
                  entry.deleted &&
                  !old.deleted)) {
            merged[entry.novelId] = entry;
          }
        }
      } catch (_) {
        // 任一侧损坏时保留另一侧。
      }
    }
    final list = merged.values.toList()
      ..sort((a, b) => a.novelId.compareTo(b.novelId));
    return jsonEncode(list.map((entry) => entry.toJson()).toList());
  }
}

int? _int(Object? value) {
  if (value is int) {
    return value;
  }
  return int.tryParse('${value ?? ''}');
}

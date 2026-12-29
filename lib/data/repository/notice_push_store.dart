import 'dart:convert';

import 'package:masiro/data/repository/model/notice_center.dart';
import 'package:masiro/data/sync/sync_events.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 消息推送设置。可见开关走 WebDAV 应用设置同步；去重状态留在本机。
class NoticePushSettings {
  const NoticePushSettings({
    this.enabled = false,
    this.novelEnabled = true,
    this.systemEnabled = true,
    this.replyEnabled = true,
    this.allAccounts = false,
    this.hideContent = false,
    this.intervalMinutes = defaultIntervalMinutes,
    this.backgroundKeepalive = false,
  });

  static const int defaultIntervalMinutes = 15;
  static const List<int> intervalOptions = <int>[1, 5, 10, 15, 30, 60];
  static const int minIntervalMinutes = 1;

  final bool enabled;
  final bool novelEnabled;
  final bool systemEnabled;
  final bool replyEnabled;
  final bool allAccounts;
  final bool hideContent;
  final int intervalMinutes;

  /// 独立于消息推送；只用于 Android/鸿蒙的常驻后台。
  final bool backgroundKeepalive;

  bool typeEnabled(NoticeTab tab) {
    return switch (tab) {
      NoticeTab.novelUpdate => novelEnabled,
      NoticeTab.system => systemEnabled,
      NoticeTab.reply => replyEnabled,
    };
  }

  bool get anyTypeEnabled => novelEnabled || systemEnabled || replyEnabled;

  NoticePushSettings copyWith({
    bool? enabled,
    bool? novelEnabled,
    bool? systemEnabled,
    bool? replyEnabled,
    bool? allAccounts,
    bool? hideContent,
    int? intervalMinutes,
    bool? backgroundKeepalive,
  }) {
    return NoticePushSettings(
      enabled: enabled ?? this.enabled,
      novelEnabled: novelEnabled ?? this.novelEnabled,
      systemEnabled: systemEnabled ?? this.systemEnabled,
      replyEnabled: replyEnabled ?? this.replyEnabled,
      allAccounts: allAccounts ?? this.allAccounts,
      hideContent: hideContent ?? this.hideContent,
      intervalMinutes: intervalMinutes ?? this.intervalMinutes,
      backgroundKeepalive: backgroundKeepalive ?? this.backgroundKeepalive,
    );
  }

  NoticePushSettings copyWithType(NoticeTab tab, bool value) {
    return switch (tab) {
      NoticeTab.novelUpdate => copyWith(novelEnabled: value),
      NoticeTab.system => copyWith(systemEnabled: value),
      NoticeTab.reply => copyWith(replyEnabled: value),
    };
  }

  @override
  bool operator ==(Object other) {
    return other is NoticePushSettings &&
        other.enabled == enabled &&
        other.novelEnabled == novelEnabled &&
        other.systemEnabled == systemEnabled &&
        other.replyEnabled == replyEnabled &&
        other.allAccounts == allAccounts &&
        other.hideContent == hideContent &&
        other.intervalMinutes == intervalMinutes &&
        other.backgroundKeepalive == backgroundKeepalive;
  }

  @override
  int get hashCode => Object.hash(
        enabled,
        novelEnabled,
        systemEnabled,
        replyEnabled,
        allAccounts,
        hideContent,
        intervalMinutes,
        backgroundKeepalive,
      );
}

class NoticePushSettingsStore {
  const NoticePushSettingsStore();

  static const String enabledKey = 'notice_push_enabled';
  static const String novelEnabledKey = 'notice_push_novel';
  static const String systemEnabledKey = 'notice_push_system';
  static const String replyEnabledKey = 'notice_push_reply';
  static const String allAccountsKey = 'notice_push_all_accounts';
  static const String hideContentKey = 'notice_push_hide_content';
  static const String intervalKey = 'notice_push_interval_minutes';
  static const String backgroundKeepaliveKey = 'notice_background_keepalive';

  Future<NoticePushSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return loadFrom(prefs);
  }

  NoticePushSettings loadFrom(SharedPreferences prefs) {
    return NoticePushSettings(
      enabled: prefs.getBool(enabledKey) ?? false,
      novelEnabled: prefs.getBool(novelEnabledKey) ?? true,
      systemEnabled: prefs.getBool(systemEnabledKey) ?? true,
      replyEnabled: prefs.getBool(replyEnabledKey) ?? true,
      allAccounts: prefs.getBool(allAccountsKey) ?? false,
      hideContent: prefs.getBool(hideContentKey) ?? false,
      intervalMinutes: _normalizeInterval(
        prefs.getInt(intervalKey) ?? NoticePushSettings.defaultIntervalMinutes,
      ),
      backgroundKeepalive: prefs.getBool(backgroundKeepaliveKey) ?? false,
    );
  }

  Future<void> save(NoticePushSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await saveTo(prefs, settings);
  }

  Future<void> saveTo(
    SharedPreferences prefs,
    NoticePushSettings settings,
  ) async {
    await prefs.setBool(enabledKey, settings.enabled);
    await prefs.setBool(novelEnabledKey, settings.novelEnabled);
    await prefs.setBool(systemEnabledKey, settings.systemEnabled);
    await prefs.setBool(replyEnabledKey, settings.replyEnabled);
    await prefs.setBool(allAccountsKey, settings.allAccounts);
    await prefs.setBool(hideContentKey, settings.hideContent);
    await prefs.setInt(intervalKey, settings.intervalMinutes);
    await prefs.setBool(backgroundKeepaliveKey, settings.backgroundKeepalive);
    // 这些是用户可见设置；一次保存只发一个应用设置事件，交给同步服务防抖。
    SyncEvents.instance.preferenceChanged(enabledKey);
  }

  static int _normalizeInterval(int value) {
    if (NoticePushSettings.intervalOptions.contains(value)) {
      return value;
    }
    return NoticePushSettings.defaultIntervalMinutes;
  }
}

/// 单个账号的通知状态：已处理的消息 ID，以及系统/回复未读数基线。
class NoticePushAccountState {
  const NoticePushAccountState({
    this.novelIds = const <String>[],
    this.systemIds = const <String>[],
    this.replyIds = const <String>[],
    this.novelInitialized = false,
    this.systemInitialized = false,
    this.replyInitialized = false,
    this.systemUnread = 0,
    this.replyUnread = 0,
  });

  final List<String> novelIds;
  final List<String> systemIds;
  final List<String> replyIds;
  final bool novelInitialized;
  final bool systemInitialized;
  final bool replyInitialized;
  final int systemUnread;
  final int replyUnread;

  NoticePushAccountState copyWith({
    List<String>? novelIds,
    List<String>? systemIds,
    List<String>? replyIds,
    bool? novelInitialized,
    bool? systemInitialized,
    bool? replyInitialized,
    int? systemUnread,
    int? replyUnread,
  }) {
    return NoticePushAccountState(
      novelIds: novelIds ?? this.novelIds,
      systemIds: systemIds ?? this.systemIds,
      replyIds: replyIds ?? this.replyIds,
      novelInitialized: novelInitialized ?? this.novelInitialized,
      systemInitialized: systemInitialized ?? this.systemInitialized,
      replyInitialized: replyInitialized ?? this.replyInitialized,
      systemUnread: systemUnread ?? this.systemUnread,
      replyUnread: replyUnread ?? this.replyUnread,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'novelIds': novelIds,
        'systemIds': systemIds,
        'replyIds': replyIds,
        'novelInitialized': novelInitialized,
        'systemInitialized': systemInitialized,
        'replyInitialized': replyInitialized,
        'systemUnread': systemUnread,
        'replyUnread': replyUnread,
      };

  static NoticePushAccountState fromJson(Map<String, dynamic> json) {
    List<String> ids(dynamic value) {
      if (value is! List) {
        return const <String>[];
      }
      return <String>[
        for (final item in value)
          if (item is String && item.isNotEmpty) item,
      ];
    }

    return NoticePushAccountState(
      novelIds: ids(json['novelIds']),
      systemIds: ids(json['systemIds']),
      replyIds: ids(json['replyIds']),
      novelInitialized: json['novelInitialized'] == true,
      systemInitialized: json['systemInitialized'] == true,
      replyInitialized: json['replyInitialized'] == true,
      systemUnread: (json['systemUnread'] as num?)?.toInt() ?? 0,
      replyUnread: (json['replyUnread'] as num?)?.toInt() ?? 0,
    );
  }
}

class NoticePushStateStore {
  const NoticePushStateStore();

  static const String prefix = 'notice_push_state_v1_';

  String _key(int userId) => '$prefix$userId';

  Future<NoticePushAccountState> load(int userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(userId));
    if (raw == null || raw.isEmpty) {
      return const NoticePushAccountState();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return NoticePushAccountState.fromJson(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (_) {
      // 状态损坏时按首次检查处理，重新建立基线。
    }
    return const NoticePushAccountState();
  }

  Future<void> save(int userId, NoticePushAccountState state) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(userId), jsonEncode(state.toJson()));
  }

  Future<void> clear(int userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(userId));
  }
}

/// 前台/后台共享的轻量运行状态，不参与同步。
class NoticePushRuntimeFlag {
  const NoticePushRuntimeFlag._();

  static const String appForegroundKey = 'notice_push_app_foreground';
}

/// 前台和后台共用的最后检查时间，避免切换模式时重复检查或漏检。
class NoticePushRuntimeStore {
  const NoticePushRuntimeStore();

  static const String lastPollAtKey = 'notice_push_last_poll_at_ms';

  Future<DateTime?> loadLastPollAt() async {
    final prefs = await SharedPreferences.getInstance();
    final milliseconds = prefs.getInt(lastPollAtKey);
    if (milliseconds == null) {
      return null;
    }
    return DateTime.fromMillisecondsSinceEpoch(milliseconds);
  }

  Future<void> saveLastPollAt(DateTime time) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(lastPollAtKey, time.millisecondsSinceEpoch);
  }
}

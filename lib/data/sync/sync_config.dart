import 'package:masiro/data/sync/sync_types.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// WebDAV 同步配置。全部存放在 SharedPreferences 中，因此手动备份会自带
/// WebDAV 配置；同步快照会通过 `webdav_` 前缀把这些键全部排除。
class SyncConfig {
  const SyncConfig({
    this.url = '',
    this.username = '',
    this.password = '',
    this.syncPassword = '',
    this.mode = WebDavSyncMode.realtime,
    this.retentionMode = WebDavRetentionMode.allPlatforms,
    this.retentionAll = defaultRetention,
    this.retentionPerPlatform = const <SyncPlatform, int>{},
    this.enabledCategories = defaultCategories,
    this.restoreLoginCookies = true,
  });

  static const int defaultRetention = 10;
  static const int minRetention = 3;
  static const int maxRetention = 100;

  static const Set<SyncCategory> defaultCategories = <SyncCategory>{
    SyncCategory.appSettings,
    SyncCategory.readerSettings,
    SyncCategory.progress,
    SyncCategory.readingHistory,
    SyncCategory.searchHistory,
  };

  final String url;
  final String username;
  final String password;
  final String syncPassword;
  final WebDavSyncMode mode;
  final WebDavRetentionMode retentionMode;
  final int retentionAll;
  final Map<SyncPlatform, int> retentionPerPlatform;
  final Set<SyncCategory> enabledCategories;

  /// 备份始终包含账号登录 Cookie；还原时是否允许在“本机该账号没有可用
  /// 登录”的情况下使用备份里的 Cookie。本机已有可用登录的账号始终保留。
  final bool restoreLoginCookies;

  bool get isConfigured => url.trim().isNotEmpty && syncPassword.isNotEmpty;

  bool get autoSyncEnabled => mode != WebDavSyncMode.manual;

  int retentionFor(SyncPlatform platform) {
    if (retentionMode == WebDavRetentionMode.allPlatforms) {
      return retentionAll;
    }
    return retentionPerPlatform[platform] ?? retentionAll;
  }

  bool isCategoryEnabled(SyncCategory category) =>
      enabledCategories.contains(category);

  /// 比较表单配置与已保存配置；用于“立即同步”前判断是否需要自动保存。
  bool sameAs(SyncConfig other) {
    if (url != other.url ||
        username != other.username ||
        password != other.password ||
        syncPassword != other.syncPassword ||
        mode != other.mode ||
        retentionMode != other.retentionMode ||
        retentionAll != other.retentionAll ||
        restoreLoginCookies != other.restoreLoginCookies) {
      return false;
    }
    if (retentionPerPlatform.length != other.retentionPerPlatform.length) {
      return false;
    }
    for (final entry in retentionPerPlatform.entries) {
      if (other.retentionPerPlatform[entry.key] != entry.value) {
        return false;
      }
    }
    if (enabledCategories.length != other.enabledCategories.length) {
      return false;
    }
    for (final category in enabledCategories) {
      if (!other.enabledCategories.contains(category)) {
        return false;
      }
    }
    return true;
  }

  SyncConfig copyWith({
    String? url,
    String? username,
    String? password,
    String? syncPassword,
    WebDavSyncMode? mode,
    WebDavRetentionMode? retentionMode,
    int? retentionAll,
    Map<SyncPlatform, int>? retentionPerPlatform,
    Set<SyncCategory>? enabledCategories,
    bool? restoreLoginCookies,
  }) {
    return SyncConfig(
      url: url ?? this.url,
      username: username ?? this.username,
      password: password ?? this.password,
      syncPassword: syncPassword ?? this.syncPassword,
      mode: mode ?? this.mode,
      retentionMode: retentionMode ?? this.retentionMode,
      retentionAll: retentionAll ?? this.retentionAll,
      retentionPerPlatform:
          retentionPerPlatform ?? this.retentionPerPlatform,
      enabledCategories: enabledCategories ?? this.enabledCategories,
      restoreLoginCookies:
          restoreLoginCookies ?? this.restoreLoginCookies,
    );
  }

  SyncConfig copyWithCategory(SyncCategory category, bool enabled) {
    final next = Set<SyncCategory>.of(enabledCategories);
    if (enabled) {
      next.add(category);
    } else {
      next.remove(category);
    }
    return copyWith(enabledCategories: next);
  }

  SyncConfig copyWithPlatformRetention(SyncPlatform platform, int count) {
    final next = Map<SyncPlatform, int>.of(retentionPerPlatform);
    next[platform] = count.clamp(minRetention, maxRetention).toInt();
    return copyWith(retentionPerPlatform: next);
  }
}

/// 从本机 SharedPreferences 读取/保存 [SyncConfig]。
class SyncConfigStore {
  const SyncConfigStore();

  static const _urlKey = '${webDavPreferencePrefix}url';
  static const _usernameKey = '${webDavPreferencePrefix}username';
  static const _passwordKey = '${webDavPreferencePrefix}password';
  static const _syncPasswordKey = '${webDavPreferencePrefix}sync_password';
  static const _modeKey = '${webDavPreferencePrefix}mode';
  static const _retentionModeKey = '${webDavPreferencePrefix}retention_mode';
  static const _retentionAllKey = '${webDavPreferencePrefix}retention_all';
  static const _restoreLoginCookiesKey =
      '${webDavPreferencePrefix}restore_login_cookies';

  static String scopeKey(SyncCategory category) =>
      '${webDavPreferencePrefix}scope_${category.wireName}';

  static String platformRetentionKey(SyncPlatform platform) =>
      '${webDavPreferencePrefix}retention_${platform.wireName}';

  static List<String> get allKeys => <String>[
        _urlKey,
        _usernameKey,
        _passwordKey,
        _syncPasswordKey,
        _modeKey,
        _retentionModeKey,
        _retentionAllKey,
        _restoreLoginCookiesKey,
        for (final category in SyncCategory.values) scopeKey(category),
        for (final platform in SyncPlatform.values)
          if (platform != SyncPlatform.unknown)
            platformRetentionKey(platform),
      ];

  Future<SyncConfig> load() async {
    final prefs = await SharedPreferences.getInstance();
    return loadFrom(prefs);
  }

  SyncConfig loadFrom(SharedPreferences prefs) {
    final retentionAll = _clampRetention(
      prefs.getInt(_retentionAllKey) ?? SyncConfig.defaultRetention,
    );
    final retentionPerPlatform = <SyncPlatform, int>{
      for (final platform in SyncPlatform.values)
        if (platform != SyncPlatform.unknown)
          platform: _clampRetention(
            prefs.getInt(platformRetentionKey(platform)) ?? retentionAll,
          ),
    };
    final enabled = <SyncCategory>{
      for (final category in SyncCategory.values)
        if (prefs.getBool(scopeKey(category)) ??
            category.defaultEnabled) category,
    };
    return SyncConfig(
      url: prefs.getString(_urlKey) ?? '',
      username: prefs.getString(_usernameKey) ?? '',
      password: prefs.getString(_passwordKey) ?? '',
      syncPassword: prefs.getString(_syncPasswordKey) ?? '',
      mode: _parseMode(prefs.getString(_modeKey)),
      retentionMode: _parseRetentionMode(
        prefs.getString(_retentionModeKey),
      ),
      retentionAll: retentionAll,
      retentionPerPlatform: retentionPerPlatform,
      enabledCategories: enabled,
      restoreLoginCookies: prefs.getBool(_restoreLoginCookiesKey) ?? true,
    );
  }

  Future<void> save(SyncConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await saveTo(prefs, config);
  }

  Future<void> saveTo(SharedPreferences prefs, SyncConfig config) async {
    await prefs.setString(_urlKey, config.url.trim());
    await prefs.setString(_usernameKey, config.username);
    await prefs.setString(_passwordKey, config.password);
    await prefs.setString(_syncPasswordKey, config.syncPassword);
    await prefs.setString(_modeKey, config.mode.name);
    await prefs.setString(_retentionModeKey, config.retentionMode.name);
    await prefs.setInt(_retentionAllKey, _clampRetention(config.retentionAll));
    await prefs.setBool(
      _restoreLoginCookiesKey,
      config.restoreLoginCookies,
    );
    for (final category in SyncCategory.values) {
      await prefs.setBool(
        scopeKey(category),
        config.isCategoryEnabled(category),
      );
    }
    for (final platform in SyncPlatform.values) {
      if (platform == SyncPlatform.unknown) {
        continue;
      }
      await prefs.setInt(
        platformRetentionKey(platform),
        _clampRetention(config.retentionFor(platform)),
      );
    }
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in allKeys) {
      await prefs.remove(key);
    }
  }

  static int _clampRetention(int value) =>
      value.clamp(SyncConfig.minRetention, SyncConfig.maxRetention).toInt();

  static WebDavSyncMode _parseMode(String? value) {
    for (final mode in WebDavSyncMode.values) {
      if (mode.name == value) {
        return mode;
      }
    }
    return WebDavSyncMode.realtime;
  }

  static WebDavRetentionMode _parseRetentionMode(String? value) {
    for (final mode in WebDavRetentionMode.values) {
      if (mode.name == value) {
        return mode;
      }
    }
    return WebDavRetentionMode.allPlatforms;
  }
}

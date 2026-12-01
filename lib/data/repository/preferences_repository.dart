import 'package:shared_preferences/shared_preferences.dart';

// Keys
const _versionKey = 'version';
const _languageKey = 'language';
const _initialRouteKey = 'initialRoute';

/// 启动页的可选项。值直接复用路由路径，避免多一层映射。
class InitialRouteOptions {
  static const home = '/home';
  static const favorites = '/favorites';
  static const more = '/more';

  static const all = <String>[favorites, home, more];

  /// 默认仍然落地收藏页（与改造前行为一致）。
  static const defaultValue = favorites;

  /// 把非法的历史值收敛到默认值。
  static String normalize(String? value) {
    if (value == null || !all.contains(value)) {
      return defaultValue;
    }
    return value;
  }
}

// Represents the current version of the shared preferences data
const _currentVersion = 10;

/// Manages all the shared preferences data used by the application
class PreferencesRepository {
  static bool _initialized = false;
  static late final SharedPreferences _prefs;

  static Future<void> init() async {
    if (_initialized) {
      return;
    }

    _initialized = true;
    _prefs = await SharedPreferences.getInstance();

    // Save current version
    await _prefs.setInt(_versionKey, _currentVersion);
  }

  PreferencesRepository();

  String get language => _prefs.getString(_languageKey) ?? 'system';

  Future<void> setLanguage(String value) async {
    await _prefs.setString(_languageKey, value);
  }

  /// 应用启动时进入的页面（`/home` / `/favorites` / `/more`）。
  String get initialRoute =>
      InitialRouteOptions.normalize(_prefs.getString(_initialRouteKey));

  Future<void> setInitialRoute(String value) async {
    await _prefs.setString(
      _initialRouteKey,
      InitialRouteOptions.normalize(value),
    );
  }
}

import 'package:shared_preferences/shared_preferences.dart';

enum DesktopCloseAction { minimize, exit }

/// 关闭主窗口时的行为。设备本地偏好，不参与同步和备份。
class DesktopCloseBehavior {
  DesktopCloseBehavior._();

  static const String actionKey = 'desktop_close_action';
  static const String rememberKey = 'desktop_close_remember';

  static Future<DesktopCloseAction?> loadRemembered() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(rememberKey) != true) return null;
    return switch (prefs.getString(actionKey)) {
      'minimize' => DesktopCloseAction.minimize,
      'exit' => DesktopCloseAction.exit,
      _ => null,
    };
  }

  static Future<void> remember(DesktopCloseAction action) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(rememberKey, true);
    await prefs.setString(
      actionKey,
      action == DesktopCloseAction.minimize ? 'minimize' : 'exit',
    );
  }

  static Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(rememberKey);
    await prefs.remove(actionKey);
  }
}

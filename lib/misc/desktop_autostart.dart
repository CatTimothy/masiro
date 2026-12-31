import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

/// 桌面端开机自启。只写本机启动项，不参与本地备份或 WebDAV。
class DesktopAutostart {
  DesktopAutostart._();

  static const String preferenceKey = 'desktop_autostart';
  static const String _windowsValueName = 'Masiro';
  static const String _windowsRunKey =
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static const String _linuxFileName = 'com.qingnovel.masiro.desktop';
  static const String _macLabel = 'com.qingnovel.masiro';

  static bool get isSupported =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  static Future<bool> isEnabled() async {
    if (!isSupported) return false;
    final actual = await _isEnabledOnSystem();
    final prefs = await SharedPreferences.getInstance();
    if ((prefs.getBool(preferenceKey) ?? false) != actual) {
      await prefs.setBool(preferenceKey, actual);
    }
    return actual;
  }

  static Future<void> setEnabled(bool enabled) async {
    if (!isSupported) return;
    if (enabled) {
      await _enableOnSystem();
    } else {
      await _disableOnSystem();
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(preferenceKey, enabled);
  }

  /// 登录项记录的是旧安装路径时，启动后按当前可执行文件重新写一次。
  static Future<void> reapplyIfEnabled() async {
    if (!isSupported) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(preferenceKey) != true) return;
    try {
      await _enableOnSystem();
    } catch (_) {
      // 桌面启动项失败不能阻断应用启动。
    }
  }

  static Future<bool> _isEnabledOnSystem() async {
    if (Platform.isWindows) {
      final result = await Process.run(
        'reg',
        <String>['query', _windowsRunKey, '/v', _windowsValueName],
      );
      return result.exitCode == 0;
    }
    if (Platform.isLinux) {
      return _linuxAutostartFile().existsSync();
    }
    if (Platform.isMacOS) {
      return _macAutostartFile().existsSync();
    }
    return false;
  }

  static Future<void> _enableOnSystem() async {
    if (Platform.isWindows) {
      final executable = Platform.resolvedExecutable;
      final result = await Process.run(
        'reg',
        <String>[
          'add',
          _windowsRunKey,
          '/v',
          _windowsValueName,
          '/t',
          'REG_SZ',
          '/d',
          '"$executable"',
          '/f',
        ],
      );
      if (result.exitCode != 0) {
        throw StateError('无法写入 Windows 启动项：${result.stderr}');
      }
      return;
    }
    if (Platform.isLinux) {
      final file = _linuxAutostartFile();
      file.parent.createSync(recursive: true);
      final executable = _desktopExec(Platform.resolvedExecutable);
      file.writeAsStringSync('''[Desktop Entry]
Type=Application
Name=真白萌
Comment=开机自动启动
Exec=$executable
Terminal=false
X-GNOME-Autostart-enabled=true
''');
      return;
    }
    if (Platform.isMacOS) {
      final file = _macAutostartFile();
      file.parent.createSync(recursive: true);
      final executable = _xmlEscape(Platform.resolvedExecutable);
      file.writeAsStringSync('''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$_macLabel</string>
  <key>ProgramArguments</key>
  <array>
    <string>$executable</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>ProcessType</key>
  <string>Interactive</string>
</dict>
</plist>
''');
    }
  }

  static Future<void> _disableOnSystem() async {
    if (Platform.isWindows) {
      final result = await Process.run(
        'reg',
        <String>['delete', _windowsRunKey, '/v', _windowsValueName, '/f'],
      );
      if (result.exitCode != 0) {
        // 值本来就不存在时也视为已关闭。
        return;
      }
      return;
    }
    if (Platform.isLinux) {
      final file = _linuxAutostartFile();
      if (file.existsSync()) file.deleteSync();
      return;
    }
    if (Platform.isMacOS) {
      final file = _macAutostartFile();
      if (file.existsSync()) file.deleteSync();
    }
  }

  static File _linuxAutostartFile() {
    final home = Platform.environment['HOME'] ?? '';
    final config = Platform.environment['XDG_CONFIG_HOME'] ??
        (home.isEmpty ? '' : '$home/.config');
    return File('$config/autostart/$_linuxFileName');
  }

  static File _macAutostartFile() {
    final home = Platform.environment['HOME'] ?? '';
    return File('$home/Library/LaunchAgents/$_macLabel.plist');
  }

  static String _desktopExec(String path) {
    final slash = String.fromCharCode(92);
    final quote = '"';
    final escaped = path
        .replaceAll(slash, slash + slash)
        .replaceAll(quote, slash + quote);
    return '"$escaped"';
  }

  static String _xmlEscape(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}

import 'dart:io';

import 'package:flutter/foundation.dart';

Future<String?> findChrome() async {
  if (Platform.isWindows) {
    return findChromeOnWindows();
  } else if (Platform.isMacOS) {
    return findChromeOnMacOS();
  } else if (Platform.isLinux) {
    return findChromeOnLinux();
  }
  return null;
}

Future<String?> findChromeOnWindows() async {
  // 优先用注册表里 chrome.exe 的默认值（Path 常常是空字符串，不能直接用）。
  try {
    final result = await Process.run(
      'powershell',
      [
        '-NoProfile',
        '-Command',
        r"(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe' -ErrorAction SilentlyContinue).'(default)'",
      ],
      runInShell: true,
    );
    final path = result.stdout.toString().trim();
    if (result.exitCode == 0 && path.isNotEmpty && File(path).existsSync()) {
      return path;
    }
  } catch (e) {
    stderr.writeln('chrome lookup failed: $e');
  }

  // 常见安装位置（含 32 位、用户级安装与 Edge 兜底）。
  final env = Platform.environment;
  final candidates = <String>[
    r'C:\Program Files\Google\Chrome\Application\chrome.exe',
    r'C:\Program Files (x86)\Google\Chrome\Application\chrome.exe',
    if (env['LOCALAPPDATA'] != null)
      '${env['LOCALAPPDATA']}\\Google\\Chrome\\Application\\chrome.exe',
    r'C:\Program Files\Microsoft\Edge\Application\msedge.exe',
    r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe',
  ];
  for (final path in candidates) {
    if (File(path).existsSync()) {
      return path;
    }
  }
  return null;
}

Future<String?> findChromeOnMacOS() async {
  try {
    final result = await Process.run(
      'mdfind',
      ['kMDItemCFBundleIdentifier=="com.google.Chrome"'],
    );

    if (result.exitCode == 0) {
      final paths = result.stdout.trim().split('\n');
      if (paths.isNotEmpty) {
        return '${paths.first}/Contents/MacOS/Google Chrome';
      }
    }
  } catch (e) {
    // 探测失败是常见情况（未安装对应浏览器），只记录不抛出。
    stderr.writeln('chrome lookup failed: $e');
  }

  return null;
}

Future<String?> findChromeOnLinux() async {
  // Use `which` command to find `google-chrome` or `chromium`
  final chromePath = await findExecutablePath('google-chrome');
  if (chromePath != null) {
    return chromePath;
  }

  final chromiumPath = await findExecutablePath('chromium');
  if (chromiumPath != null) {
    return chromiumPath;
  }

  final chromiumBrowserPath = await findExecutablePath('chromium-browser');
  if (chromiumBrowserPath != null) {
    return chromiumBrowserPath;
  }

  return null;
}

Future<String?> findExecutablePath(String executableName) async {
  try {
    final result = await Process.run('which', [executableName]);
    if (result.exitCode == 0) {
      return result.stdout.trim();
    }
  } catch (e) {
    debugPrint('The `which` command is unavailable.');
  }
  return null;
}

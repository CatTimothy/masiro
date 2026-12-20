import 'dart:io';

import 'package:flutter/services.dart';
import 'package:masiro/misc/platform.dart';
import 'package:webview_cookie_manager/webview_cookie_manager.dart';

/// 鸿蒙侧 EntryAbility 里实现的通道，用 ArkWeb 原生读取 cookie。
const _ohosCookieChannel = MethodChannel('com.qingnovel.masiro/cookies');

/// 清除登录 WebView 自己的 Cookie，避免「添加账号」时读到上一个账号的
/// 会话和 cf_clearance。只清 WebView；应用账号 Cookie 在 UserDao 中，不受影响。
/// 登录 WebView 需要允许第三方 Cookie：CF Managed Challenge 运行在
/// challenges.cloudflare.com iframe 中。Android 在插件控制器上设置；
/// Harmony 通过 EntryAbility 的 ArkWeb 原生通道设置。
Future<void> enableThirdPartyCookiesForLogin() async {
  if (!isOhos) {
    return;
  }
  try {
    await _ohosCookieChannel.invokeMethod<void>('enableThirdPartyCookies');
  } on MissingPluginException {
    // 旧原生端没有该通道方法时忽略。
  } on PlatformException {
    // 设置失败不阻断登录；用户可在验证页手动完成。
  }
}

Future<void> clearWebViewCookiesForLogin() async {
  if (isOhos) {
    try {
      await _ohosCookieChannel.invokeMethod<void>('clearCookies');
      return;
    } on MissingPluginException {
      // 通道不支持时退回插件/jS 清理。
    } on PlatformException {
      // 清 Cookie 失败不阻断登录，继续尝试插件清理。
    }
  }
  try {
    await WebviewCookieManager().clearCookies();
  } catch (_) {
    // 插件不可用或平台不支持时忽略，页面加载后仍可手动完成验证。
  }
}

/// 读取 WebView 登录后的 cookie。
///
/// 平台差异：
/// - Android / iOS / 桌面：用 `webview_cookie_manager` 插件（能读到 HttpOnly）。
/// - HarmonyOS：走 EntryAbility 的 ArkWeb 原生通道，能读到 HttpOnly 会话 Cookie。
Future<List<Cookie>> readWebViewCookies({
  required String url,
  required Future<Object> Function(String javaScript) runJavaScript,
}) async {
  if (isOhos) {
    try {
      // 优先用原生通道：能读到 HttpOnly 会话 cookie。
      final raw = await _ohosCookieChannel.invokeMethod<String>(
        'getCookies',
        {'url': url},
      );
      final native = _parseCookieString(raw);
      if (native.isNotEmpty) {
        return native;
      }
    } on MissingPluginException {
      // 通道不可用时退回 JavaScript。
    } on PlatformException {
      // 原生读取失败也退回 JavaScript。
    }
    return _readCookiesByJavaScript(runJavaScript);
  }
  return WebviewCookieManager().getCookies(url);
}

List<Cookie> _parseCookieString(String? raw) {
  if (raw == null || raw.isEmpty) {
    return const [];
  }
  final cookies = <Cookie>[];
  for (final item in raw.split(';')) {
    final pair = item.trim();
    final index = pair.indexOf('=');
    if (index <= 0) {
      continue;
    }
    cookies.add(Cookie(pair.substring(0, index), pair.substring(index + 1)));
  }
  return cookies;
}

Future<List<Cookie>> _readCookiesByJavaScript(
  Future<Object> Function(String javaScript) runJavaScript,
) async {
  final result = await runJavaScript('document.cookie');
  final text = result.toString().replaceAll('"', '');
  if (text.isEmpty) {
    return const [];
  }
  final cookies = <Cookie>[];
  for (final item in text.split(';')) {
    final pair = item.trim();
    final index = pair.indexOf('=');
    if (index <= 0) {
      continue;
    }
    cookies.add(Cookie(pair.substring(0, index), pair.substring(index + 1)));
  }
  return cookies;
}

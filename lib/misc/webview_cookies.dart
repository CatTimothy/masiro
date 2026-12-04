import 'dart:io';

import 'package:flutter/services.dart';
import 'package:masiro/misc/platform.dart';
import 'package:webview_cookie_manager/webview_cookie_manager.dart';

/// 鸿蒙侧 EntryAbility 里实现的通道，用 ArkWeb 原生读取 cookie。
const _ohosCookieChannel = MethodChannel('com.qingnovel.masiro/cookies');

/// 读取 WebView 登录后的 cookie。
///
/// 平台差异：
/// - Android / iOS / 桌面：用 `webview_cookie_manager` 插件（能读到 HttpOnly）。
/// - HarmonyOS：该插件没有鸿蒙实现，退回 `document.cookie`。
///   如果站点把会话 cookie 设为 HttpOnly，这里会读不到，需要改用接口登录。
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

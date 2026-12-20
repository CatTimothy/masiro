import 'dart:io';

import 'package:flutter/services.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/url.dart';
import 'package:webview_cookie_manager/webview_cookie_manager.dart';

/// 鸿蒙侧 EntryAbility 里实现的通道，用 ArkWeb 原生读取 cookie。
const _ohosCookieChannel = MethodChannel('com.qingnovel.masiro/cookies');

/// Cloudflare 的挑战/清关 Cookie。它们不是账号登录态，不能和
/// 站点账号 Cookie 一起清掉；Cloudflare 文档明确要求 WebView 保留这些
/// Cookie 和本地存储，否则容易出现反复验证。
bool isCloudflareCookieName(String name) {
  final lower = name.toLowerCase();
  return lower == 'cf_clearance' ||
      lower.startsWith('cf_') ||
      lower.startsWith('__cf') ||
      lower.startsWith('_cf');
}

/// 清除登录 WebView 的账号相关 Cookie，但保留 Cloudflare Cookie。
/// 应用账号 Cookie 在 UserDao 中，不受影响。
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

Future<void> seedCloudflareCookiesForLogin(List<Cookie> cookies) async {
  if (!isOhos || cookies.isEmpty) {
    return;
  }
  try {
    final serialized = cookies.map((cookie) {
      var line = '${cookie.name}=${cookie.value}; Path=${cookie.path}';
      final domain = cookie.domain;
      if (domain != null && domain.isNotEmpty) {
        line = '$line; Domain=$domain';
      }
      if (cookie.secure) {
        line = '$line; Secure';
      }
      if (cookie.httpOnly) {
        line = '$line; HttpOnly';
      }
      return line;
    }).toList();
    await _ohosCookieChannel.invokeMethod<void>('setLoginCookies', {
      'url': MasiroUrl.baseUrlWithoutSlash,
      'cookies': serialized,
    });
  } on MissingPluginException {
    // 旧原生端没有该通道方法时忽略。
  } on PlatformException {
    // 写入失败后正常走 CF 验证。
  }
}

Future<void> clearWebViewCookiesForLogin() async {
  if (isOhos) {
    try {
      await _ohosCookieChannel.invokeMethod<void>(
        'clearLoginCookies',
        {'url': MasiroUrl.baseUrlWithoutSlash},
      );
      return;
    } on MissingPluginException {
      // 旧原生端不支持选择性清理时不要退化为 clearAllCookies，
      // 否则会把 CF 的 Cookie 也清掉，反而触发反复验证。
    } on PlatformException {
      // 清理失败不阻断登录；保留 CF 状态优先。
    }
    return;
  }

  try {
    final manager = WebviewCookieManager();
    final url = MasiroUrl.baseUrlWithoutSlash;
    final cookies = await manager.getCookies(url);
    final stale = cookies
        .where((cookie) => !isCloudflareCookieName(cookie.name))
        .toList();
    if (stale.isEmpty) {
      return;
    }
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    for (final cookie in stale) {
      cookie.expires = epoch;
    }
    // 只让非 CF Cookie 过期；不要调用 clearCookies()，否则 CF 状态也被清掉。
    await manager.setCookies(stale);
  } catch (_) {
    // 清理失败时保留现有 Cookie；CF 状态比“干净会话”更重要。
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

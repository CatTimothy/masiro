import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/webview_cookies.dart';
import 'package:webview_cef/webview_cef.dart' as cef;
import 'package:webview_flutter/webview_flutter.dart' as wf;

/// 登录页使用的浏览器内核。
///
/// 原生表单不直接发 HTTP 登录请求；CF/CSRF 和站点真正提交都必须在
/// 浏览器上下文里完成。桌面端使用内置 CEF（webview_cef），移动端使用
/// webview_flutter/ArkWeb。
abstract class LoginBrowser {
  Future<void> open();

  Future<void> reloadLogin();

  Future<String?> evaluate(String script);

  Future<List<Cookie>> readCookies();

  Future<void> dispose();

  Widget buildView(BuildContext context);
}

Future<LoginBrowser> createLoginBrowser() async {
  if (isDesktop) {
    return _DesktopLoginBrowser.create();
  }
  return _MobileLoginBrowser();
}

String? _decodeJsResult(Object? raw) {
  if (raw == null) {
    return null;
  }
  final text = raw.toString();
  if (text.length >= 2 && text.startsWith('"') && text.endsWith('"')) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is String) {
        return decoded;
      }
    } catch (_) {
      // 不是 JSON 编码的字符串，按原样返回。
    }
  }
  return text;
}

const _uaOverride = String.fromEnvironment('MASIRO_LOGIN_UA');

const _ohosLoginUserAgent =
    'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

class _MobileLoginBrowser implements LoginBrowser {
  final wf.WebViewController _controller = wf.WebViewController()
    ..setJavaScriptMode(wf.JavaScriptMode.unrestricted);

  @override
  Future<void> open() async {
    await clearWebViewCookiesForLogin();
    final ua = _uaOverride.isNotEmpty
        ? _uaOverride
        : (isOhos ? _ohosLoginUserAgent : null);
    if (ua != null) {
      await _controller.setUserAgent(ua);
    }
    await _controller.loadRequest(Uri.parse(MasiroUrl.loginUrl));
  }

  @override
  Future<void> reloadLogin() async {
    await _controller.loadRequest(Uri.parse(MasiroUrl.loginUrl));
  }

  @override
  Future<String?> evaluate(String script) async {
    final raw = await _controller.runJavaScriptReturningResult(script);
    return _decodeJsResult(raw);
  }

  @override
  Future<List<Cookie>> readCookies() {
    return readWebViewCookies(
      url: MasiroUrl.baseUrlWithoutSlash,
      runJavaScript: _controller.runJavaScriptReturningResult,
    );
  }

  @override
  Future<void> dispose() async {}

  @override
  Widget buildView(BuildContext context) {
    return wf.WebViewWidget(controller: _controller);
  }
}

Future<void>? _cefInitialization;

Future<void> _ensureCefInitialized() {
  return _cefInitialization ??= _initializeCef();
}

String _normalizeSystemLocale(String raw) {
  var value = raw.trim();
  if (value.isEmpty || value == 'C' || value == 'POSIX') {
    return 'en-US';
  }
  value = value.split('.').first.split('@').first.replaceAll('_', '-');
  final parts = value.split('-').where((part) => part.isNotEmpty).toList();
  if (parts.isEmpty) {
    return 'en-US';
  }
  final language = parts.first.toLowerCase();
  if (parts.length == 1) {
    return language == 'zh' ? 'zh-CN' : language;
  }
  if (language == 'zh') {
    final lower = parts.map((part) => part.toLowerCase()).toList();
    if (lower.contains('hant') || lower.contains('tw')) {
      return lower.contains('hk') ? 'zh-HK' : 'zh-TW';
    }
    if (lower.contains('mo')) {
      return 'zh-MO';
    }
    if (lower.contains('hk')) {
      return 'zh-HK';
    }
    if (lower.contains('hans') || lower.contains('cn')) {
      return 'zh-CN';
    }
  }
  final rest = parts.skip(1).map((part) {
    if (part.length == 2) {
      return part.toUpperCase();
    }
    if (part.length == 4) {
      return '${part[0].toUpperCase()}${part.substring(1).toLowerCase()}';
    }
    return part;
  }).join('-');
  return '$language-$rest';
}

String _systemAcceptLanguage(String locale) {
  final language = locale.split('-').first;
  final entries = <String>[locale];
  if (language != locale) {
    entries.add('$language;q=0.9');
  }
  if (language != 'en') {
    entries.add('en;q=0.8');
  }
  return entries.join(',');
}

String _preferredSystemLocale() {
  final preferred = ui.PlatformDispatcher.instance.locale;
  if (preferred.languageCode.isNotEmpty) {
    return preferred.toLanguageTag();
  }
  return Platform.localeName;
}

Future<void> _initializeCef() async {
  final locale = _normalizeSystemLocale(_preferredSystemLocale());
  await cef.WebviewManager().initialize(
    locale: locale,
    acceptLanguage: _systemAcceptLanguage(locale),
  ).timeout(
        const Duration(seconds: 20),
      );
}

class _DesktopLoginBrowser implements LoginBrowser {
  _DesktopLoginBrowser(this._controller);

  final cef.WebViewController _controller;

  static Future<_DesktopLoginBrowser> create() async {
    await _ensureCefInitialized();
    final controller = cef.WebviewManager().createWebView(
      loading: const Center(child: CircularProgressIndicator()),
    );
    return _DesktopLoginBrowser(controller);
  }

  @override
  Future<void> open() async {
    // 先创建 CEF 浏览器，再清 Cookie。webview_cef 的全局 CookieManager
    // 在还没有创建任何浏览器实例时可能拿不到；此前在 initialize 前清
    // Cookie，会卡在 visitAllCookies，导致登录一直转圈。
    await _controller.initialize('about:blank').timeout(
      const Duration(seconds: 15),
    );
    await _clearCefCookies();
    await _controller.loadUrl(MasiroUrl.loginUrl).timeout(
      const Duration(seconds: 15),
    );
  }

  @override
  Future<void> reloadLogin() async {
    if (_controller.value) {
      await _controller.loadUrl(MasiroUrl.loginUrl);
      return;
    }
    await open();
  }

  @override
  Future<String?> evaluate(String script) async {
    final raw = await _controller.evaluateJavascript(script).timeout(
          const Duration(seconds: 20),
        );
    return _decodeJsResult(raw);
  }

  @override
  Future<List<Cookie>> readCookies() async {
    final raw = await cef.WebviewManager()
        .visitUrlCookies('masiro.me', true)
        .timeout(const Duration(seconds: 5));
    final cookies = <Cookie>[];
    if (raw is Map) {
      for (final domainEntry in raw.entries) {
        final values = domainEntry.value;
        if (values is! Map) {
          continue;
        }
        for (final entry in values.entries) {
          try {
            cookies.add(Cookie('${entry.key}', '${entry.value}'));
          } catch (_) {
            // 个别站点 Cookie 不满足 dart:io 的校验时跳过，保留其余会话。
          }
        }
      }
    }
    return cookies;
  }

  Future<void> _clearCefCookies() async {
    try {
      final manager = cef.WebviewManager();
      final raw = await manager
          .visitAllCookies()
          .timeout(const Duration(seconds: 2));
      if (raw is! Map) {
        return;
      }
      for (final domainEntry in raw.entries) {
        var domain = '${domainEntry.key}';
        if (domain.startsWith('.')) {
          domain = domain.substring(1);
        }
        final values = domainEntry.value;
        if (values is! Map) {
          continue;
        }
        for (final entry in values.keys) {
          try {
            await manager
                .deleteCookie(domain, '$entry')
                .timeout(const Duration(seconds: 1));
          } catch (_) {
            // 清孤立 Cookie 失败不阻断登录。
          }
        }
      }
    } catch (_) {
      // 读取 CEF Cookie 失败/超时不阻塞登录页加载。
    }
  }

  @override
  Future<void> dispose() async {
    await _controller.dispose();
  }

  @override
  Widget buildView(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _controller,
      builder: (_, ready, __) {
        return ready ? _controller.webviewWidget : _controller.loadingWidget;
      },
    );
  }
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/webview_cookies.dart';
import 'package:webview_cef/webview_cef.dart' as cef;
import 'package:webview_flutter/webview_flutter.dart' as wf;
import 'package:webview_flutter_android/webview_flutter_android.dart';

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

Future<LoginBrowser> createLoginBrowser({
  void Function(String message)? onConsoleMessage,
}) async {
  if (isDesktop) {
    return _DesktopLoginBrowser.create(onConsoleMessage: onConsoleMessage);
  }
  return _MobileLoginBrowser(onConsoleMessage: onConsoleMessage);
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
  _MobileLoginBrowser({this.onConsoleMessage}) {
    _controller
      ..setJavaScriptMode(wf.JavaScriptMode.unrestricted)
      ..setOnConsoleMessage((message) {
        onConsoleMessage?.call('${message.level.name}: ${message.message}');
      });
  }

  final void Function(String message)? onConsoleMessage;
  final wf.WebViewController _controller = wf.WebViewController();

  @override
  Future<void> open() async {
    if (Platform.isAndroid) {
      final platform = _controller.platform;
      if (platform is AndroidWebViewController) {
        // Android WebView 默认禁用第三方 Cookie；Cloudflare 挑战在
        // challenges.cloudflare.com iframe 中运行，需要打开该开关。
        await platform.setAcceptThirdPartyCookies(true);
      }
    }
    if (isOhos) {
      await enableThirdPartyCookiesForLogin();
    }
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

Future<void> _initializeCef() async {
  await cef.WebviewManager().initialize();
}

class _DesktopLoginBrowser implements LoginBrowser {
  _DesktopLoginBrowser(this._controller);

  final cef.WebViewController _controller;

  static Future<_DesktopLoginBrowser> create({
    void Function(String message)? onConsoleMessage,
  }) async {
    await _ensureCefInitialized();
    final controller = cef.WebviewManager().createWebView(
      loading: const Center(child: CircularProgressIndicator()),
    );
    controller.setWebviewListener(
      cef.WebviewEventsListener(
        onConsoleMessage: (level, message, source, line) {
          onConsoleMessage?.call('console[$level]: $message ($source:$line)');
        },
      ),
    );
    return _DesktopLoginBrowser(controller);
  }

  @override
  Future<void> open() async {
    await _clearCefCookies();
    await _controller.initialize(MasiroUrl.loginUrl);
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
    final raw = await _controller.evaluateJavascript(script);
    return _decodeJsResult(raw);
  }

  @override
  Future<List<Cookie>> readCookies() async {
    final raw = await cef.WebviewManager().visitUrlCookies('masiro.me', true);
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
    final manager = cef.WebviewManager();
    final raw = await manager.visitAllCookies();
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
          await manager.deleteCookie(domain, '$entry');
        } catch (_) {
          // 清孤立 Cookie 失败不阻断登录。
        }
      }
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

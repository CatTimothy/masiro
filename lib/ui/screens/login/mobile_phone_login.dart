import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/webview_cookies.dart';
import 'package:webview_flutter/webview_flutter.dart';

bool _initialized = false;

/// 与 Chrome 一致的 UA：WebView 默认 UA 常被 Cloudflare 直接拦截。
const _userAgent =
    'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

class MobilePhoneLogin extends StatefulWidget {
  const MobilePhoneLogin({super.key});

  @override
  State<MobilePhoneLogin> createState() => _MobilePhoneLoginState();
}

class _MobilePhoneLoginState extends State<MobilePhoneLogin> {
  late final WebViewController controller;

  int loadingPercentage = 0;

  @override
  void initState() {
    super.initState();
    _initWebViewController();
    _showLoginTip();
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Scaffold(
      appBar: AppBar(
        title: Text(localizations.login),
        actions: [
          IconButton(
            icon: const Icon(Icons.check_rounded),
            onPressed: () => _saveCookies(context),
          ),
        ],
      ),
      body: Column(
        children: [
          // 顶部状态栏区域：跟随顶栏配色（紫色）。
          Container(
            height: MediaQuery.of(context).padding.top,
            color: Theme.of(context).appBarTheme.backgroundColor ??
                Theme.of(context).colorScheme.surface,
          ),
          // 其余安全区跟随网页（白色），左右 inset 也不会露出紫色。
          Expanded(
            child: ColoredBox(
              color: Colors.white,
              child: SafeArea(
                top: false,
                child: Stack(
                  children: [
                    WebViewWidget(controller: controller),
                    if (loadingPercentage < 100)
                      LinearProgressIndicator(
                        color: Colors.lightGreen,
                        value: loadingPercentage / 100.0,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _initWebViewController() {
    final navigationDelegate = NavigationDelegate(
      onPageStarted: (url) {
        setState(() {
          loadingPercentage = 0;
        });
      },
      onProgress: (progress) {
        setState(() {
          loadingPercentage = progress;
        });
      },
      onPageFinished: (url) {
        setState(() {
          loadingPercentage = 100;
        });
      },
    );
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      // 用桌面 Chrome 的 UA，减少 Cloudflare 把 WebView 判为自动化流量。
      ..setUserAgent(_userAgent)
      ..setNavigationDelegate(navigationDelegate)
      ..loadRequest(Uri.parse(MasiroUrl.loginUrl));
  }

  void _showLoginTip() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_initialized) {
        return;
      }
      _initialized = true;
      final localizations = context.localizations();
      SmartDialog.showToast(
        localizations.mobilePhoneLoginTip,
        displayTime: const Duration(seconds: 10),
      );
    });
  }

  void _saveCookies(BuildContext context) async {
    const baseUrlWithoutSlash = MasiroUrl.baseUrlWithoutSlash;
    // 鸿蒙没有 webview_cookie_manager 插件，helper 内部会改用 document.cookie。
    final cookies = await readWebViewCookies(
      url: baseUrlWithoutSlash,
      runJavaScript: controller.runJavaScriptReturningResult,
    );
    if (!context.mounted) {
      return;
    }
    if (cookies.isEmpty) {
      // 没读到 cookie（鸿蒙上常见于 HttpOnly 或通道不可用）：
      // 不要以为登录成功就跳走，否则会以游客身份进入首页。
      context.localizations().errorUnauthorized.toast();
      return;
    }
    final bloc = context.read<UserBloc>();
    final failure = await bloc.saveCurrentCookieAndUser(cookies);
    if (!context.mounted) {
      return;
    }
    if (failure != null) {
      failure.localizedMessage(context.localizations()).toast();
      return;
    }
    GoRouter.of(context).go(RoutePath.favorites);
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/platform.dart';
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
        // 状态栏图标颜色跟随主题，否则从冷启动直接进登录页时会沿用白色图标，
        // 看起来就是「状态栏白了一块」。
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness:
              Theme.of(context).brightness == Brightness.light
                  ? Brightness.dark
                  : Brightness.light,
          statusBarBrightness:
              Theme.of(context).brightness == Brightness.light
                  ? Brightness.light
                  : Brightness.dark,
        ),
        leading: IconButton(
          // 「添加账号」进来时也必须有退出入口，否则只能停在这个登录页。
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(RoutePath.home);
            }
          },
          icon: const Icon(Icons.close_rounded),
        ),
        title: Text(localizations.login),
        actions: [
          IconButton(
            icon: const Icon(Icons.check_rounded),
            onPressed: () => _saveCookies(context),
          ),
        ],
      ),
      // 只让安全区跟随网页（白色）；状态栏区域由 AppBar 自己处理，
      // 不能再额外加一条 padding.top 的色块，否则顶栏会凭空高出状态栏那么多。
      body: ColoredBox(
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
      ..setNavigationDelegate(navigationDelegate);
    if (isOhos) {
      // 仅鸿蒙需要伪装成 Chrome：Android 自带的 WebView UA 已能通过 Cloudflare，
      // 反过来在 Android 10 这类老 WebView 上伪装新版 Chrome 会让 CF 验证卡死。
      unawaited(controller.setUserAgent(_userAgent));
    }
    unawaited(controller.loadRequest(Uri.parse(MasiroUrl.loginUrl)));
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

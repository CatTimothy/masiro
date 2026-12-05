import 'dart:async';
import 'dart:io';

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
import 'package:webview_flutter_android/webview_flutter_android.dart';

bool _initialized = false;

/// 与 Chrome 一致的 UA：WebView 默认 UA 常被 Cloudflare 直接拦截。
/// 可用 `--dart-define=MASIRO_LOGIN_UA=...` 覆盖登录 WebView 的 UA，
/// 方便在真机上尝试不同 UA 是否能通过 Cloudflare 验证。
const _uaOverride = String.fromEnvironment('MASIRO_LOGIN_UA');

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

  /// 主框架加载失败时的错误描述，用于在页面上直接显示。
  String? lastError;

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
      // 顶栏（含状态栏）用主题色，网页四周的安全区用白色：
      // 与交接版本一致——安全区不能跟着顶栏一起变紫。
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
              if (lastError != null)
                Align(
                  alignment: Alignment.topCenter,
                  child: Material(
                    color: Colors.red.shade50,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '网页加载失败：$lastError',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              setState(() => lastError = null);
                              controller.reload();
                            },
                            child: const Text('重试'),
                          ),
                        ],
                      ),
                    ),
                  ),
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
      onWebResourceError: (error) {
        // 真机（尤其老 Android）上页面加载失败时给出可见提示，
        // 否则只会看到空白/卡住的验证页。
        if (error.isForMainFrame ?? false) {
          lastError = '${error.errorCode} ${error.description}';
          if (mounted) {
            setState(() {});
          }
        }
      },
    );
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(navigationDelegate);
    // Android 10 等老设备上，默认的混合合成模式会让 WebView 停止重绘
    // （Cloudflare 验证圈卡住）。改用 virtualDisplay 合成，兼容性最好。
    if (!isOhos && Platform.isAndroid) {
      final platform = controller.platform;
      if (platform is AndroidWebViewController) {
        unawaited(
          platform.setDisplayMode(AndroidWebViewDisplayMode.virtualDisplay),
        );
      }
    }
    final ua = _uaOverride.isNotEmpty
        ? _uaOverride
        : (isOhos ? _userAgent : null);
    if (ua != null) {
      unawaited(controller.setUserAgent(ua));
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

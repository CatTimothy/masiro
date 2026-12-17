import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/bloc/global/user/user_event.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/debug_tools.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/webview_cookies.dart';
import 'package:masiro/ui/screens/settings/backup_import_dialog.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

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

  /// WebView 内的 JS 报错 / 页面异常，用于在真机上排查验证卡住的原因。
  final List<String> pageLogs = [];
  String? pageUserAgent;

  @override
  void initState() {
    super.initState();
    _initWebViewController();
    _showLoginTip();
  }

  /// 没登录成功时也能直接导入一份备份（账号会写进本地库）。
  Future<void> _importBackup(BuildContext context) async {
    final ok = await showBackupImportDialog(context);
    if (!ok || !context.mounted) {
      return;
    }
    // 把导入的当前账号 cookie 灌回 dio，并刷新 UserBloc（否则还要再登录一次）
    try {
      await getIt<UserRepository>().activateImportedAccount();
    } catch (error) {
      getIt<Logger>().e('activateImportedAccount failed', error: error);
    }
    if (!context.mounted) {
      return;
    }
    context.read<UserBloc>().add(UserInitialized());
    context.localizations().backupActivated.toast();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(RoutePath.favorites);
    }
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
          if (showDebugTools)
            IconButton(
              tooltip: '导出登录诊断日志',
              icon: const Icon(Icons.download_rounded),
              onPressed: _exportDebugLog,
            ),
          IconButton(
            tooltip: localizations.backupImport,
            icon: const Icon(Icons.settings_backup_restore_rounded),
            onPressed: () => _importBackup(context),
          ),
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
              if (showDebugTools &&
                  (pageLogs.isNotEmpty || pageUserAgent != null))
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Material(
                    color: Colors.black.withValues(alpha: 0.75),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (pageUserAgent != null)
                            Text(
                              'UA: $pageUserAgent',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                              ),
                            ),
                          ...pageLogs.map(
                            (l) => Text(
                              l,
                              style: const TextStyle(
                                color: Colors.orangeAccent,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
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
      onPageFinished: (url) async {
        setState(() {
          loadingPercentage = 100;
        });
        // 抓取 UA 与 JS 报错，方便在真机上定位 Cloudflare 验证卡住的原因。
        try {
          final ua = await controller.runJavaScriptReturningResult(
            'navigator.userAgent',
          );
          pageUserAgent = '$ua'.replaceAll('"', '');
          await controller.runJavaScript('''
            window.onerror = function(m, s, l, c, e) {
              MasiroConsole.postMessage('onerror: ' + m + ' @' + l);
            };
            window.addEventListener('unhandledrejection', function(ev) {
              MasiroConsole.postMessage('reject: ' + ev.reason);
            });
          ''');
          if (mounted) setState(() {});
        } catch (_) {
          // 注入失败不影响登录。
        }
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
      ..addJavaScriptChannel(
        'MasiroConsole',
        onMessageReceived: (message) {
          pageLogs.add(message.message);
          if (pageLogs.length > 5) {
            pageLogs.removeAt(0);
          }
          if (mounted) setState(() {});
        },
      )
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(navigationDelegate);
    final ua = _uaOverride.isNotEmpty
        ? _uaOverride
        : (isOhos ? _userAgent : null);
    if (ua != null) {
      unawaited(controller.setUserAgent(ua));
    }
    unawaited(controller.loadRequest(Uri.parse(MasiroUrl.loginUrl)));
  }

  /// 仅 debug 包可见：把登录页诊断信息 + 最近的应用日志收集起来，
  /// 弹窗展示并复制到剪贴板（分享文件在部分机型上会丢附件）。
  Future<void> _exportDebugLog() async {
    final buffer = StringBuffer()
      ..writeln('time: ${DateTime.now().toIso8601String()}')
      ..writeln('os: ${Platform.operatingSystem}')
      ..writeln('ua: ${pageUserAgent ?? "-"}')
      ..writeln('lastError: ${lastError ?? "-"}')
      ..writeln('loadingPercentage: $loadingPercentage')
      ..writeln('--- page logs ---');
    for (final line in pageLogs) {
      buffer.writeln(line);
    }

    // 附上最近的应用日志（logs 目录里最新的一份）。
    try {
      final support = await getApplicationSupportDirectory();
      final logDir = Directory(p.join(support.path, 'logs'));
      if (logDir.existsSync()) {
        final files = logDir.listSync().whereType<File>().toList()
          ..sort((a, b) => b.path.compareTo(a.path));
        if (files.isNotEmpty) {
          final lines = await files.first.readAsLines();
          buffer
            ..writeln('--- app log (${p.basename(files.first.path)}) ---')
            ..writeln(lines.skip(lines.length > 200 ? lines.length - 200 : 0).join('\n'));
        }
      }
    } catch (_) {
      // 读不到日志不影响导出。
    }

    final text = buffer.toString();
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) {
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('登录诊断日志（已复制）'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(
              text,
              style: const TextStyle(fontSize: 11),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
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

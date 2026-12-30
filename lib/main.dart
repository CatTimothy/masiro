import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;
import 'package:audio_service_mpris/audio_service_mpris.dart';
import 'package:audio_service_win/audio_service_win.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/database/migration/migration.dart';
import 'package:masiro/data/network/cloudflare_challenge.dart';
import 'package:masiro/data/repository/home_widget_service.dart';
import 'package:masiro/data/repository/image_cache_cleaner.dart';
import 'package:masiro/data/repository/notice_notification_service.dart';
import 'package:masiro/data/repository/notice_push_navigation.dart';
import 'package:masiro/data/repository/notice_push_runtime.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/back_exit_handler.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/cookie.dart';
import 'package:masiro/misc/deep_link_handler.dart';
import 'package:masiro/misc/desktop_autostart.dart';
import 'package:masiro/misc/desktop_notification_service.dart';
import 'package:masiro/misc/eink_device.dart';
import 'package:masiro/misc/offline_download.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/reader_font.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/step_scroll.dart';
import 'package:masiro/misc/system_library.dart';
import 'package:masiro/misc/update_popup.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/tts/reader_tts_service.dart';
import 'package:masiro/tts/tts_widget_service.dart';
import 'package:masiro/ui/app.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
import 'package:window_manager/window_manager.dart';

const MethodChannel _showUiChannel =
    MethodChannel('com.qingnovel.masiro/ui');

bool _uiStarted = false;
String _initialLocation = RoutePath.login;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 桌面缺少 libmpv 时只停用朗读，不能挡住界面启动。
  SystemLibraries.initializeAudio();
  if (Platform.isWindows || Platform.isLinux) {
    // 桌面媒体会话的 Dart 平台实现显式注册，避免只编译了原生插件却没有
    // 接管 audio_service_platform_interface。
    if (Platform.isWindows) AudioServiceWin.registerWith();
    if (Platform.isLinux) AudioServiceMpris.registerWith();
  }

  if (isDesktop) {
    await windowManager.ensureInitialized();
    const windowOptions = WindowOptions(title: appName, center: true);
    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  try {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  } catch (_) {
    // 后台 FlutterEngine 没有 Activity/Window，可能没有平台处理器；
    // 这里不能因此中断后台 TTS 启动。
  }
  // 鸿蒙/Android 15 强制 edge-to-edge：手动把系统栏设为全透明，
  // 否则手势条区域会盖一层灰色遮罩。
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarContrastEnforced: false,
    ),
  );

  // 只在鸿蒙上先渲染启动占位页（鸿蒙引擎首帧前是白屏）。
  // Android 上第二次 runApp 会重建 root widget，Android 10 等老系统里
  // 会把 WebView 平台视图的重绘通道打乱，表现为登录页卡住不动。
  if (isOhos) {
    runApp(const BootstrapLoadingApp());
  }

  final startupWatch = Stopwatch()..start();
  try {
    await _prepareCore(startupWatch);
  } catch (error, stackTrace) {
    // 启动失败时不要留白屏：直接显示错误，方便在真机上定位（尤其是鸿蒙）。
    runApp(BootstrapErrorApp(error: '$error', stackTrace: '$stackTrace'));
    return;
  }
  await _startUi();
}

/// 后台 TTS 入口：只初始化数据和 TTS，不执行 runApp。
/// 用户之后打开 App 时，原生侧通知同一个引擎 showUi，再复用这里的初始化。
@pragma('vm:entry-point')
Future<void> ttsBackgroundMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  final startupWatch = Stopwatch()..start();
  try {
    await _prepareCore(startupWatch);
  } catch (error, stackTrace) {
    debugPrint('background TTS prepare failed: $error\n$stackTrace');
    return;
  }
  _showUiChannel.setMethodCallHandler((call) async {
    if (call.method == 'showUi') {
      await _startUi();
      return true;
    }
    return null;
  });
  // 必须在安装 showUi 处理器之后才发送 ready，保证原生侧看到 ready 时
  // 已经可以把无窗口引擎切到前台 UI。
  TtsWidgetService.instance.start();
}

Future<void> _prepareCore(Stopwatch startupWatch) async {
  await setupGetIt();
  DesktopNotificationService.instance.onTtsCommand =
      TtsWidgetService.instance.handleCommand;
  DesktopNotificationService.instance.onTtsRefresh = () =>
      ReaderTtsService.instance.refreshDesktopNotification(force: true);
  final getItMs = startupWatch.elapsedMilliseconds;

  _setupErrorHandling(getIt<Logger>());
  if (SystemLibraries.isMissing(SystemLibrary.mpv)) {
    getIt<Logger>().e(
      '音频初始化失败，朗读不可用（Linux 请安装 libmpv）',
      error: SystemLibraries.audioError,
      stackTrace: SystemLibraries.audioStackTrace,
    );
  }

  try {
    await performMigrationIfNeeded();
  } catch (error, stackTrace) {
    getIt<Logger>().e('迁移失败', error: error, stackTrace: stackTrace);
  }
  final migrationMs = startupWatch.elapsedMilliseconds - getItMs;

  await PreferencesRepository.init();
  if (isDesktop) {
    await DesktopAutostart.reapplyIfEnabled();
  }
  final cookies = await getCookies();
  _initialLocation =
      cookies.isEmpty ? RoutePath.login : PreferencesRepository().initialRoute;
  getIt<Logger>().i(
    '$appName started. getIt=${getItMs}ms migration=${migrationMs}ms '
    'total=${startupWatch.elapsedMilliseconds}ms '
    'os=${Platform.operatingSystem} ohos=$isOhos mobile=$isMobilePhone',
  );
}

Future<void> _startUi() async {
  if (_uiStarted) return;
  _uiStarted = true;
  await enableReduceMotionOnEink(PreferencesRepository());
  // 非手机旧字号归一化：只做一次，手机不改写。
  try {
    await migrateReaderFontSizeIfNeeded();
  } catch (error, stackTrace) {
    getIt<Logger>().e('阅读字号归一化失败', error: error, stackTrace: stackTrace);
  }
  // 字体：加载导入的阅读字体 / 界面字体，并恢复选择
  final prefs0 = PreferencesRepository();
  readerFontFamilyNotifier.value = prefs0.readerFontFamily;
  uiFontFamilyNotifier.value = prefs0.uiFontFamily;
  await loadCustomReaderFont(prefs0);
  await loadCustomUiFont(prefs0);
  // 简繁转换设置（默认不转换）
  ZhConversion.apply(PreferencesRepository().zhVariant);
  // 离线下载任务（不自动继续，上次没下完的会以暂停状态出现在下载页）
  await OfflineDownloadManager.instance.ensureLoaded();

  TtsWidgetService.instance.start();

  // 首帧后再设置一次：部分平台（Android/鸿蒙）在首帧后会重置系统栏样式，
  // 导致底部手势条区域又变回纯色块。
  WidgetsBinding.instance.addPostFrameCallback((_) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarContrastEnforced: false,
      ),
    );
  });

  installStepScrollForEasyRefresh();
  final router = buildRouter(initialLocation: _initialLocation);
  appRouter = router;
  deepLinkRouter = router;
  if (isAndroid) {
    _setupCloudflareRecovery(router);
  }
  runApp(App(router: router));
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(
      UpdatePopupService.maybeShow()
          .then((_) => SystemLibraries.maybeRemindOnStartup()),
    );
  });
  ImageCacheCleaner.scheduleStartup();
  final noticeService = NoticeNotificationService.instance;
  noticeService.setPayloadHandler(NoticePushNavigation.handlePayload);
  // 插件初始化全部放到首帧之后：通知/后台服务启动失败或卡顿不能挡住界面。
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    try {
      await NoticePushRuntime.instance.initialize();
    } catch (error, stackTrace) {
      getIt<Logger>().e(
        'notification runtime init failed',
        error: error,
        stackTrace: stackTrace,
      );
    }
    try {
      await noticeService.bindLaunchPayload();
    } catch (error, stackTrace) {
      getIt<Logger>().e(
        'bind notification launch failed',
        error: error,
        stackTrace: stackTrace,
      );
    }
    HomeWidgetService.instance.scheduleUpdate(
      delay: const Duration(seconds: 4),
    );
    TtsWidgetService.instance.start();
  });
}

/// 直连请求被 Cloudflare 拦截时，打开验证页让用户完成验证。
void _setupCloudflareRecovery(GoRouter router) {
  getIt<CloudflareRecovery>()
    ..canVerify = (() =>
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed)
    ..verifier = (uri, staleClearance) async {
      final clearance = await router.push<String>(
        RoutePath.cloudflareVerify,
        extra: {'url': '$uri', 'staleClearance': staleClearance},
      );
      return clearance == null
          ? null
          : CloudflareVerifyResult(clearance.isEmpty ? null : clearance);
    };
}

/// Routes uncaught errors to the logger so that they end up in the log file.
void _setupErrorHandling(Logger logger) {
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    logger.e(
      'Unhandled FlutterError',
      error: details.exception,
      stackTrace: details.stack,
    );
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    logger.e('Uncaught error', error: error, stackTrace: stack);
    return true;
  };
}


/// 启动失败时显示的兜底页面（避免真机白屏）。
class BootstrapErrorApp extends StatelessWidget {
  const BootstrapErrorApp({
    super.key,
    required this.error,
    required this.stackTrace,
  });

  final String error;
  final String stackTrace;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '启动失败 / Startup failed',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                SelectableText(error),
                const SizedBox(height: 12),
                SelectableText(
                  stackTrace,
                  style: const TextStyle(fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


/// 启动过程中的占位页，避免真机出现纯白屏。
class BootstrapLoadingApp extends StatelessWidget {
  const BootstrapLoadingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Builder(
        builder: (context) {
          // 启动占位页也要跟随系统深浅色：
          // 之前写死浅色底，夜间模式下会在开屏之后闪一下白/浅紫。
          final isDark =
              MediaQuery.platformBrightnessOf(context) == Brightness.dark;
          return Scaffold(
            backgroundColor:
                isDark ? const Color(0xFF121212) : const Color(0xFFF8F6FC),
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Image.asset(
                      'assets/icon/icon.png',
                      width: 104,
                      height: 104,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: 26,
                    height: 26,
                    child: AppLoadingIndicator(
                      strokeWidth: 2.6,
                      color: isDark ? Colors.white54 : const Color(0xFF547DD1),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}


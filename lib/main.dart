import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/database/migration/migration.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/back_exit_handler.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/cookie.dart';
import 'package:masiro/misc/deep_link_handler.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/app.dart';
import 'package:window_manager/window_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (isDesktop) {
    await windowManager.ensureInitialized();
    const windowOptions = WindowOptions(title: appName, center: true);
    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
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

  final startupWatch = Stopwatch()..start();
  await setupGetIt();
  final getItMs = startupWatch.elapsedMilliseconds;

  _setupErrorHandling(getIt<Logger>());

  await performMigrationIfNeeded();
  final migrationMs = startupWatch.elapsedMilliseconds - getItMs;

  await PreferencesRepository.init();
  // 未登录（没有 cookie）时直接进登录页，避免首页/收藏以游客身份请求报错。
  final cookies = await getCookies();
  final initialLocation = cookies.isEmpty
      ? RoutePath.login
      : PreferencesRepository().initialRoute;

  getIt<Logger>().i(
    '$appName started. getIt=${getItMs}ms migration=${migrationMs}ms '
    'total=${startupWatch.elapsedMilliseconds}ms '
    'os=${Platform.operatingSystem} ohos=$isOhos mobile=$isMobilePhone',
  );

  final router = buildRouter(initialLocation: initialLocation);
  appRouter = router;
  deepLinkRouter = router;
  runApp(App(router: router));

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

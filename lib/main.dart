import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/database/migration/migration.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/constant.dart';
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

  await setupGetIt();

  _setupErrorHandling(getIt<Logger>());

  await performMigrationIfNeeded();

  await PreferencesRepository.init();
  final initialLocation = PreferencesRepository().initialRoute;

  getIt<Logger>().i('$appName started.');

  runApp(App(router: buildRouter(initialLocation: initialLocation)));

  // 每天首次启动：对所有已登录账号做一次自动签到（站点加载任意页面即签到）。
  unawaited(_autoSignInAllAccounts());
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

/// 每个自然日只跑一次的自动签到。
Future<void> _autoSignInAllAccounts() async {
  final prefs = PreferencesRepository();
  final today = DateTime.now().toIso8601String().substring(0, 10);
  if (prefs.lastAutoSignInDate == today) {
    return;
  }
  await prefs.setLastAutoSignInDate(today);
  try {
    final count = await getIt<UserRepository>().signInAllAccounts();
    getIt<Logger>().i('auto sign-in finished: $count accounts');
  } catch (e) {
    getIt<Logger>().w('auto sign-in failed: $e');
  }
}

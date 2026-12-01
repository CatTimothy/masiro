import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/database/migration/migration.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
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

  await setupGetIt();

  _setupErrorHandling(getIt<Logger>());

  await performMigrationIfNeeded();

  await PreferencesRepository.init();
  final initialLocation = PreferencesRepository().initialRoute;

  getIt<Logger>().i('$appName started.');

  runApp(App(router: buildRouter(initialLocation: initialLocation)));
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

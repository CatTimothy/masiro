import 'dart:io';

import 'package:flutter/services.dart';
import 'package:logger/logger.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/platform.dart';

/// 同步期间的原生状态卡片。Android/Harmony/iOS 各自实现，桌面端为空操作。
class SyncMessageCard {
  SyncMessageCard();

  static const MethodChannel _channel = MethodChannel(
    'com.qingnovel.masiro/sync',
  );

  bool _started = false;

  bool get _supported =>
      isOhos || Platform.isAndroid || Platform.isIOS;

  Future<void> start() async {
    if (!_supported || _started) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('startSyncCard');
      _started = true;
    } catch (error) {
      _warn('start sync card failed: $error');
    }
  }

  Future<void> stop() async {
    if (!_supported || !_started) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('stopSyncCard');
    } catch (error) {
      _warn('stop sync card failed: $error');
    } finally {
      _started = false;
    }
  }

  static void _warn(String message) {
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().w(message);
    }
  }
}

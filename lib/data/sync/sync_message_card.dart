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
  String? _direction;

  bool get _supported =>
      isOhos || Platform.isAndroid || Platform.isIOS;

  Future<void> start() async {
    if (!_supported || _started) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('startSyncCard');
      _started = true;
      _direction = null;
    } catch (error) {
      _warn('start sync card failed: $error');
    }
  }

  /// 更新卡片上的方向文案。只接受 `upload` / `download`；检查阶段保持
  /// 原文案，不提前误报方向。
  Future<void> updateDirection(String direction) async {
    if (!_supported || !_started) {
      return;
    }
    if (direction != 'upload' && direction != 'download') {
      return;
    }
    if (_direction == direction) {
      return;
    }
    try {
      await _channel.invokeMethod<void>(
        'updateSyncCard',
        <String, Object>{'direction': direction},
      );
      _direction = direction;
    } catch (error) {
      _warn('update sync card failed: $error');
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
      _direction = null;
    }
  }

  static void _warn(String message) {
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().w(message);
    }
  }
}

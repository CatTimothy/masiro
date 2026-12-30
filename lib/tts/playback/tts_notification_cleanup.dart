import 'dart:io';

import 'package:flutter/services.dart';
import 'package:masiro/tts/tts_log.dart';

class TtsNotificationCleanup {
  TtsNotificationCleanup._();

  static const MethodChannel _channel =
      MethodChannel('com.qingnovel.masiro/tts');

  static Future<int?> _cancelNow() async {
    if (!Platform.isAndroid) return null;
    try {
      final remaining = await _channel.invokeMethod<int>(
        'cancelNotification',
        <String, Object>{'finalize': true},
      );
      return remaining;
    } catch (error) {
      TtsLog.i('tts-notification cleanup failed: $error');
      return null;
    }
  }

  /// 停止播放器之前先抑制并取消通知，避免服务销毁后卡片仍由系统保留。
  static Future<void> suppressBeforeStop() async {
    final remaining = await _cancelNow();
    TtsLog.i('tts-notification pre-stop cleanup remaining=$remaining');
  }

  /// idle 处理完后再做一次最终清理。
  static Future<void> finalizeAfterIdle() async {
    await Future<void>.delayed(const Duration(milliseconds: 160));
    final remaining = await _cancelNow();
    TtsLog.i('tts-notification final cleanup remaining=$remaining');
  }

  /// 已停止状态下手动删除通知时使用。
  static Future<void> cancel() async {
    await suppressBeforeStop();
    await finalizeAfterIdle();
  }
}

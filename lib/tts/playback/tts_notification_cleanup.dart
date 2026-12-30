import 'package:flutter/services.dart';
import 'package:masiro/tts/tts_log.dart';

class TtsNotificationCleanup {
  TtsNotificationCleanup._();

  static const MethodChannel _channel =
      MethodChannel('com.qingnovel.masiro/tts');

  static Future<void> cancel() async {
    try {
      // 立即清掉 audio_service 的 notificationCreated，避免它随后再次发布媒体卡片。
      await _channel.invokeMethod<bool>(
        'cancelNotification',
        <String, Object>{'finalize': false},
      );
      TtsLog.i('tts-notification immediate cleanup requested');
    } catch (error) {
      TtsLog.i('tts-notification immediate cleanup failed: $error');
    }
    // 等 audio_service 处理完 idle 更新后再写最终媒体状态，避免它随后又写回。
    await Future<void>.delayed(const Duration(milliseconds: 160));
    try {
      await _channel.invokeMethod<bool>(
        'cancelNotification',
        <String, Object>{'finalize': true},
      );
      TtsLog.i('tts-notification final cleanup requested');
    } catch (error) {
      TtsLog.i('tts-notification final cleanup failed: $error');
    }
  }
}

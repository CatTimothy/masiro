import 'package:flutter/services.dart';
import 'package:masiro/tts/tts_log.dart';

class TtsNotificationCleanup {
  TtsNotificationCleanup._();

  static const MethodChannel _channel =
      MethodChannel('com.qingnovel.masiro/tts');

  static Future<void> cancel() async {
    // 等 audio_service 处理完 idle 更新后再做最终清理，避免它随后又写回媒体状态。
    await Future<void>.delayed(const Duration(milliseconds: 160));
    try {
      await _channel.invokeMethod<bool>('cancelNotification');
      TtsLog.i('tts-notification cleanup requested');
    } catch (error) {
      TtsLog.i('tts-notification cancel failed: $error');
    }
  }
}

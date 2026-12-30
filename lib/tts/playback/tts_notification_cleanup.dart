import 'package:flutter/services.dart';
import 'package:masiro/tts/tts_log.dart';

class TtsNotificationCleanup {
  TtsNotificationCleanup._();

  static const MethodChannel _channel =
      MethodChannel('com.qingnovel.masiro/tts');

  static Future<void> cancel() async {
    try {
      await _channel.invokeMethod<bool>('cancelNotification');
      TtsLog.i('tts-notification cleanup requested');
    } catch (error) {
      TtsLog.i('tts-notification cancel failed: $error');
    }
  }
}

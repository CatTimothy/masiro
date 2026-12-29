import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:masiro/di/get_it.dart';

/// TTS 诊断日志。统一加 `tts:` 前缀，方便在应用日志里筛选。
/// 绝不记录自定义 TTS 的密钥、正文或 Cookie。
class TtsLog {
  TtsLog._();

  static void i(String message) {
    final line = 'tts: $message';
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().i(line);
    } else {
      debugPrint(line);
    }
  }

  static void e(String message, {Object? error, StackTrace? stackTrace}) {
    final line = 'tts: $message';
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().e(
        line,
        error: error,
        stackTrace: stackTrace,
      );
    } else {
      debugPrint('$line error=$error');
    }
  }
}

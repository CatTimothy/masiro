import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:masiro/misc/platform.dart';

/// 目前 TTS 播放栈覆盖 Android/iOS/macOS。鸿蒙和 Windows/Linux 的
/// audio_service/just_audio/flutter_tts 适配还没完成，先不暴露入口。
bool get isTtsSupported {
  if (kIsWeb || isOhos) return false;
  return Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
}

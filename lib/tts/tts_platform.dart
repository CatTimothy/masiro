import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:masiro/misc/platform.dart';

/// TTS 播放栈覆盖 Android、iOS、macOS、Windows、Linux 和 HarmonyOS。
/// Linux 只支持在线和自定义语音，系统引擎入口隐藏。
bool get isTtsSupported {
  if (kIsWeb) return false;
  return Platform.isAndroid ||
      Platform.isIOS ||
      Platform.isMacOS ||
      Platform.isWindows ||
      Platform.isLinux ||
      isOhos;
}

/// 本机系统 TTS 是否可用。
/// Linux 没有 flutter_tts 实现；HarmonyOS 通过支持 synthesizeToFile 的
/// flutter_tts_ohos 实现系统引擎。
bool get isTtsSystemSupported {
  if (kIsWeb || Platform.isLinux) return false;
  return Platform.isAndroid ||
      Platform.isIOS ||
      Platform.isMacOS ||
      Platform.isWindows ||
      isOhos;
}

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:masiro/misc/desktop_shortcut.dart';
import 'package:masiro/misc/platform.dart';

/// 所有 App 内长按统一触感：Android 用 Flutter，鸿蒙用原生 vibrator。
void triggerLongPressHaptic() {
  if (!isAndroid && !isOhos) {
    return;
  }
  if (isOhos) {
    unawaited(vibrateShortcutHaptic());
  } else {
    unawaited(HapticFeedback.mediumImpact());
  }
}

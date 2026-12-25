import 'dart:async';

import 'package:flutter/services.dart';
import 'package:masiro/misc/platform.dart';

/// Android 显式长按入口的反馈；鸿蒙由全局 LongPressHapticDetector 统一处理。
void triggerLongPressHaptic() {
  if (!isAndroid) {
    return;
  }
  unawaited(HapticFeedback.mediumImpact());
}

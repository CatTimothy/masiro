import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:logger/logger.dart';
import 'package:masiro/di/get_it.dart';

/// 音量键翻页。
///
/// 参考 VeneraX：原生侧用 EventChannel 推事件，Android 在 onKeyDown 拦截
/// KEYCODE_VOLUME_UP/DOWN（返回 true 时不调系统音量）。
/// Dart 侧订阅即开启、取消订阅即关闭，因此只有阅读页会拦截。
class VolumeKeys {
  VolumeKeys._();

  static const _channel = EventChannel('com.qingnovel.masiro/volume');
  static StreamSubscription<dynamic>? _subscription;

  /// 1 = 音量上，2 = 音量下。
  static void attach({
    required VoidCallback onVolumeUp,
    required VoidCallback onVolumeDown,
  }) {
    if (!defaultTargetPlatform.isAndroidOrOhos) {
      return;
    }
    getIt<Logger>().i('volume: attach');
    _subscription?.cancel();
    _subscription = _channel.receiveBroadcastStream().listen(
      (event) {
        getIt<Logger>().i('volume: event=$event');
        if (event == 1) {
          onVolumeUp();
        } else if (event == 2) {
          onVolumeDown();
        }
      },
      onError: (Object error) => getIt<Logger>().e('volume: error', error: error),
    );
  }

  static Future<void> detach() async {
    await _subscription?.cancel();
    _subscription = null;
  }
}

extension on TargetPlatform {
  bool get isAndroidOrOhos =>
      this == TargetPlatform.android || name == 'ohos';
}

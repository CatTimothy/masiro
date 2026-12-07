import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 音量键翻页。
///
/// - Android：MainActivity 拦截 KEYCODE_VOLUME_UP/DOWN，通过 MethodChannel 通知 Dart。
/// - iOS：系统不提供监听音量键的公开 API（只能用 MPVolumeView + 播放静音音频的
///   变通方案，体验不稳定），暂不启用。
/// - 鸿蒙：需要在 OHOS 侧把按键事件转发给 Flutter，目前暂不启用。
class VolumeKeys {
  VolumeKeys._();

  static const _channel = MethodChannel('com.qingnovel.masiro/volume');

  static bool get isSupported => defaultTargetPlatform == TargetPlatform.android;

  static Future<void> setEnabled(
    bool enabled, {
    VoidCallback? onVolumeUp,
    VoidCallback? onVolumeDown,
  }) async {
    if (!isSupported) {
      return;
    }
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'volumeUp':
          onVolumeUp?.call();
        case 'volumeDown':
          onVolumeDown?.call();
      }
      return null;
    });
    await _channel.invokeMethod<void>('setEnabled', {'enabled': enabled});
  }
}

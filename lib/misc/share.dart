import 'package:flutter/services.dart';
import 'package:masiro/misc/platform.dart';
import 'package:share_plus/share_plus.dart';

const MethodChannel _filesChannel = MethodChannel('com.qingnovel.masiro/files');

/// 系统分享：
/// - 鸿蒙：走原生通道 `shareText`（与日志分享同一个原生方法）
/// - 安卓 / iOS：系统分享面板（share_plus）
/// - 桌面：返回 false，由调用方改为复制链接
Future<bool> trySystemShare(String text) async {
  if (isOhos) {
    try {
      final shared = await _filesChannel.invokeMethod<bool>(
        'shareText',
        {'text': text},
      );
      return shared ?? false;
    } catch (_) {
      return false;
    }
  }
  if (isMobilePhone) {
    try {
      await SharePlus.instance.share(ShareParams(text: text));
      return true;
    } catch (_) {
      return false;
    }
  }
  return false;
}

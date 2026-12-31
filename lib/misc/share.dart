import 'package:flutter/services.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/toast.dart';
import 'package:share_plus/share_plus.dart';

const MethodChannel _filesChannel = MethodChannel('com.qingnovel.masiro/files');
const MethodChannel _shareChannel = MethodChannel('com.qingnovel.masiro/share');

/// 一次分享多个条目，每个一行「标题 链接」；不能系统分享时改为复制，
/// 并提示 [copiedMessage]。
Future<void> shareItems(
  Iterable<({String title, String link})> items, {
  required String copiedMessage,
}) async {
  final text = [
    for (final item in items)
      item.title.isEmpty ? item.link : '${item.title} ${item.link}',
  ].join('\n');
  await shareText(text, copiedMessage: copiedMessage);
}

/// 分享一段文字；不能系统分享时（桌面）改为复制，并提示 [copiedMessage]。
Future<void> shareText(String text, {required String copiedMessage}) async {
  if (text.isEmpty || await trySystemShare(text)) {
    return;
  }
  await Clipboard.setData(ClipboardData(text: text));
  copiedMessage.toast();
}

/// 系统分享：
/// - 鸿蒙：走原生通道 `shareText`（与日志分享同一个原生方法）
/// - 安卓：原生 `shareText`，分享 Intent 带 NEW_TASK，避免目标应用被压进本应用任务栈
/// - iOS：系统分享面板（share_plus）
/// - 桌面：返回 false，由调用方改为复制链接
Future<bool> trySystemShare(String text) async {
  if (isAndroid) {
    try {
      final shared = await _shareChannel.invokeMethod<bool>(
        'shareText',
        {'text': text},
      );
      return shared ?? false;
    } on MissingPluginException {
      // 旧版 Android 宿主退回 share_plus。
    } catch (_) {
      return false;
    }
  }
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

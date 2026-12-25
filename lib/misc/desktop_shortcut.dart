import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:logger/logger.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/shortcut_icon.dart';
import 'package:masiro/misc/toast.dart';

const _shortcutChannel = MethodChannel('com.qingnovel.masiro/shortcut');

/// 请求系统把当前小说/论坛/帖子添加到桌面（Android / HarmonyOS）。
Future<bool> tryPinDesktopShortcut({
  required String shortcutId,
  required String label,
  required String route,
  String? iconPath,
}) async {
  if (!isAndroid && !isOhos) {
    return false;
  }
  try {
    return await _shortcutChannel.invokeMethod<bool>('pinShortcut', {
          'shortcutId': shortcutId,
          'label': label,
          'route': route,
          'iconPath': iconPath ?? '',
        }) ??
        false;
  } on MissingPluginException {
    return false;
  } catch (_) {
    return false;
  }
}

/// 长按分享按钮时调用：轻震动并请求系统加桌。
Future<void> pinDesktopShortcut(
  BuildContext context, {
  required String shortcutId,
  required String label,
  required String route,
  String? iconUrl,
}) async {
  if (!isAndroid && !isOhos) {
    return;
  }
  await HapticFeedback.mediumImpact();
  final iconPath = await prepareShortcutIcon(iconUrl);
  getIt<Logger>().i('shortcut pin request: $shortcutId icon=${iconPath ?? ''}');
  final added = await tryPinDesktopShortcut(
    shortcutId: shortcutId,
    label: label,
    route: route,
    iconPath: iconPath,
  );
  getIt<Logger>().i('shortcut pin result: $shortcutId added=$added');
  if (!context.mounted) {
    return;
  }
  final localizations = context.localizations();
  if (added) {
    localizations.pinShortcutSent.toast();
  } else {
    localizations.pinShortcutFailed.toast();
  }
}

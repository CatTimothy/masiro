import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:logger/logger.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/shortcut_icon.dart';
import 'package:masiro/misc/toast.dart';

const _shortcutChannel = MethodChannel('com.qingnovel.masiro/shortcut');

/// 鸿蒙长按分享图标时调用原生震动。
Future<void> vibrateShortcutHaptic() async {
  if (!isOhos) {
    return;
  }
  try {
    await _shortcutChannel.invokeMethod<void>('vibrate');
  } on MissingPluginException {
    // 通道不存在时忽略。
  } catch (error) {
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().w('shortcut vibrate failed: $error');
    }
  }
}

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

/// 长按分享按钮时调用：请求系统把当前内容添加到桌面。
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
  final iconPath = await prepareShortcutIcon(iconUrl);
  getIt<Logger>().i(
    'shortcut pin request: $shortcutId icon=${iconPath ?? ''} url=${iconUrl ?? ''}',
  );
  if (iconPath == null) {
    getIt<Logger>().w('shortcut pin aborted: $shortcutId icon missing');
    if (context.mounted) {
      context.localizations().pinShortcutFailed.toast();
    }
    return;
  }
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

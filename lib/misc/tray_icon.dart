import 'dart:io';

import 'package:flutter/material.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/context.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

class MenuItemKey {
  static const String show = 'show_window';
  static const String hide = 'hide_window';
  static const String history = 'history';
  static const String favorites = 'favorites';
  static const String signIn = 'sign_in';
  static const String resumeTts = 'resume_tts';
  static const String settings = 'settings';
  static const String exit = 'exit_app';
}

AppLocalizations? _localizations;

Future<void> initSystemTray(BuildContext context) async {
  _localizations = context.localizations();

  await trayManager.setIcon(
    Platform.isWindows
        ? 'assets/icon/tray_icon.ico'
        : 'assets/icon/icon.png',
  );

  await updateTrayMenu(windowVisible: true);
}

/// 按窗口当前是否可见重建托盘菜单：可见时只显示「隐藏窗口」，
/// 隐藏时只显示「显示窗口」。
Future<void> updateTrayMenu({required bool windowVisible}) async {
  final localizations = _localizations;
  if (localizations == null) {
    return;
  }

  final Menu menu = Menu(
    items: [
      if (windowVisible)
        MenuItem(
          key: MenuItemKey.hide,
          label: localizations.hideWindow,
        )
      else
        MenuItem(
          key: MenuItemKey.show,
          label: localizations.showWindow,
        ),
      MenuItem.separator(),
      MenuItem(
        key: MenuItemKey.history,
        label: localizations.history,
      ),
      MenuItem(
        key: MenuItemKey.favorites,
        label: localizations.favorites,
      ),
      MenuItem(
        key: MenuItemKey.signIn,
        label: localizations.signIn,
      ),
      MenuItem(
        key: MenuItemKey.resumeTts,
        label: '继续播放',
      ),
      MenuItem(
        key: MenuItemKey.settings,
        label: localizations.settings,
      ),
      MenuItem.separator(),
      MenuItem(
        key: MenuItemKey.exit,
        label: localizations.exit,
      ),
    ],
  );

  await trayManager.setContextMenu(menu);
}

/// 恢复窗口并同步托盘菜单；托盘菜单和桌面通知共用。
///
/// Linux(GTK) 下窗口被 hide 后再 show，Flutter 视图不会自动重绘，
/// 会一直黑屏；这里先恢复最小化状态，再微调一次窗口尺寸并强制排一帧，
/// 促使引擎重新渲染。
Future<void> showDesktopWindow() async {
  if (await windowManager.isMinimized()) {
    await windowManager.restore();
  }
  await windowManager.show();
  await windowManager.focus();

  if (Platform.isLinux) {
    // show() 返回时 GTK 窗口可能尚未完成 map，此时调整尺寸不会触发重绘，
    // 表现为需要点两次才能显示；等待窗口 map 完成后再调整。
    await Future<void>.delayed(const Duration(milliseconds: 150));
    final size = await windowManager.getSize();
    await windowManager.setSize(Size(size.width + 1, size.height));
    await windowManager.setSize(size);
  }
  WidgetsBinding.instance.scheduleForcedFrame();
  await updateTrayMenu(windowVisible: true);
}

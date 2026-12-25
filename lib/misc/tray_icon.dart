import 'package:flutter/material.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/context.dart';
import 'package:tray_manager/tray_manager.dart';

class MenuItemKey {
  static const String show = 'show_window';
  static const String hide = 'hide_window';
  static const String exit = 'exit_app';
}

AppLocalizations? _localizations;

Future<void> initSystemTray(BuildContext context) async {
  _localizations = context.localizations();

  await trayManager.setIcon(
    'assets/icon/icon.png',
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
        key: MenuItemKey.exit,
        label: localizations.exit,
      ),
    ],
  );

  await trayManager.setContextMenu(menu);
}

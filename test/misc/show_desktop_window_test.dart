import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/tray_icon.dart';

void main() {
  testWidgets('恢复窗口后托盘菜单改为「隐藏窗口」', (tester) async {
    final windowCalls = <String>[];
    final menus = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('window_manager'),
      (call) async {
        windowCalls.add(call.method);
        return switch (call.method) {
          'isMinimized' => false,
          'getBounds' => {'x': 0.0, 'y': 0.0, 'width': 800.0, 'height': 600.0},
          _ => true,
        };
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('tray_manager'),
      (call) async {
        if (call.method == 'setContextMenu') {
          menus.add('${call.arguments}');
        }
        return true;
      },
    );

    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (value) {
            context = value;
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.runAsync(() async {
      await initSystemTray(context);
      await updateTrayMenu(windowVisible: false);
      expect(menus.last, contains(MenuItemKey.show));
      await showDesktopWindow();
    });

    expect(windowCalls, containsAllInOrder(['show', 'focus']));
    expect(menus.last, contains(MenuItemKey.hide));
    expect(menus.last, isNot(contains(MenuItemKey.show)));
  });
}

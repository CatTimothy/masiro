import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/sync/sync_types.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/system_library.dart';
import 'package:masiro/ui/widgets/system_library_dialog.dart';

void main() {
  test('按发行版给出安装命令', () {
    const mpv = [SystemLibrary.mpv];
    expect(
      installCommandFor(mpv, 'NAME="Kali GNU/Linux"\nID=kali\nID_LIKE=debian'),
      'sudo apt install libmpv2',
    );
    expect(
      installCommandFor(mpv, 'ID=linuxmint\nID_LIKE="ubuntu debian"'),
      'sudo apt install libmpv2',
    );
    expect(installCommandFor(mpv, 'ID=fedora'), 'sudo dnf install mpv-libs');
    expect(installCommandFor(mpv, 'ID=arch'), 'sudo pacman -S mpv');
    expect(
      installCommandFor(mpv, 'ID="opensuse-leap"\nID_LIKE="suse opensuse"'),
      'sudo zypper install libmpv2',
    );
    expect(installCommandFor(mpv, 'ID=nixos'), isNull);
    expect(installCommandFor(mpv, ''), isNull);
    // 缺少多个时合并成一条命令。
    expect(
      installCommandFor(SystemLibrary.values, 'ID=debian'),
      'sudo apt install libmpv2 espeak-ng xdg-utils',
    );
  });

  test('在 PATH 里查找命令', () {
    final directory = Directory.systemTemp.createTempSync('masiro_path');
    addTearDown(() => directory.deleteSync(recursive: true));
    File('${directory.path}/espeak-ng').createSync();
    final path = '/nonexistent::${directory.path}';
    expect(hasExecutable('espeak-ng', path: path), isTrue);
    expect(hasExecutable('espeak', path: path), isFalse);
  });

  test('「不再提醒」只留在本机', () {
    expect(isDeviceLocalPreferenceKey('system_library_dont_remind'), isTrue);
    expect(
      isLocalBackupExcludedPreferenceKey('system_library_dont_remind'),
      isTrue,
    );
  });

  Future<List<bool>> open(
    WidgetTester tester, {
    required String? command,
    required bool showDontRemind,
  }) async {
    final results = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        builder: FlutterSmartDialog.init(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => results.add(
              await showSystemLibraryDialog(
                context,
                missing: SystemLibrary.values,
                installCommand: command,
                showDontRemind: showDontRemind,
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return results;
  }

  testWidgets('显示命令、可复制，勾选不再提醒后返回 true', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    final results = await open(
      tester,
      command: 'sudo apt install libmpv2',
      showDontRemind: true,
    );
    for (final name in ['libmpv:', 'espeak-ng:', 'xdg-open:']) {
      expect(find.textContaining(name), findsOneWidget);
    }
    expect(find.text('sudo apt install libmpv2'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.copy_rounded));
    await tester.pump();
    expect(copied, 'sudo apt install libmpv2');
    await tester.pumpAndSettle(const Duration(seconds: 3));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.tap(find.byType(TextButton).last);
    await tester.pumpAndSettle();
    expect(results, [true]);
  });

  testWidgets('认不出发行版时只显示说明；点朗读时没有不再提醒', (tester) async {
    final results = await open(tester, command: null, showDontRemind: false);
    expect(find.byIcon(Icons.copy_rounded), findsNothing);
    expect(find.byType(CheckboxListTile), findsNothing);
    await tester.tap(find.byType(TextButton).last);
    await tester.pumpAndSettle();
    expect(results, [false]);
  });
}

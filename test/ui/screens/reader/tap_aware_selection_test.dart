import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/ui/screens/reader/reader_screen.dart';
import 'package:masiro/ui/screens/reader/vertical_text.dart';

void main() {
  testWidgets('长按选词后松手，不会立刻清掉选区', (tester) async {
    final selectionChanges = <bool>[];

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh', 'TW'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: TapAwareSelection(
            onTap: () {},
            onSearchSelection: (_) {},
            onWebSearch: (_) {},
            onSelectionChanged: selectionChanges.add,
            child: const Align(
              alignment: Alignment.topLeft,
              child: Text('长按选择这段文字'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.longPress(find.text('长按选择这段文字'));
    await tester.pumpAndSettle();

    expect(selectionChanges, contains(true));
    expect(
      selectionChanges.last,
      isTrue,
      reason: '长按产生选区后，抬手（pointer up）不能当成普通点击把选区清掉',
    );

    // 选中菜单跟随界面语言。
    final l10n = lookupAppLocalizations(
      Localizations.localeOf(tester.element(find.byType(TapAwareSelection))),
    );
    for (final label in [
      l10n.copyText,
      l10n.selectAll,
      l10n.searchInChapter,
      l10n.searchWeb,
      l10n.share,
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(l10n.searchWeb, '網路搜尋');
  });

  for (final vertical in [false, true]) {
    testWidgets('鼠标长按选字并弹出菜单，短按仍是点击（直排：$vertical）',
        (tester) async {
      var taps = 0;
      final selectionChanges = <bool>[];
      const text = '鼠标长按选择这段文字';
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: TapAwareSelection(
              onTap: () => taps++,
              onSelectionChanged: selectionChanges.add,
              child: Center(
                child: vertical
                    ? const RotatedBox(
                        quarterTurns: 1,
                        child: VerticalText(
                          span: TextSpan(
                            text: text,
                            style: TextStyle(fontSize: 20),
                          ),
                        ),
                      )
                    : const Text(text),
              ),
            ),
          ),
        ),
      );
      final target = tester.getCenter(
        vertical ? find.byType(VerticalText) : find.text(text),
      );
      await tester.tapAt(target, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 500));
      expect(taps, 1);
      expect(selectionChanges, isEmpty);

      final gesture = await tester.startGesture(
        target,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(selectionChanges, [true]);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(selectionChanges, [true]);
      expect(taps, 1);
      final l10n = lookupAppLocalizations(const Locale('zh'));
      expect(find.text(l10n.copyText), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    '桌面端点选字菜单的分享：复制选中文字并提示',
    (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          builder: FlutterSmartDialog.init(),
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: TapAwareSelection(
              onTap: () {},
              child: const Center(child: Text('Hello')),
            ),
          ),
        ),
      );
      await tester.longPress(find.text('Hello'));
      await tester.pumpAndSettle();
      final l10n = lookupAppLocalizations(const Locale('zh'));
      await tester.tap(find.text(l10n.share));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(copied, 'Hello');
      expect(find.text(l10n.copied), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
}

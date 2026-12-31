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

  for (final mirrored in [false, true]) {
    testWidgets('直排触控拖动选取手柄：往下拖就往下选（镜像：$mirrored）',
        (tester) async {
      var selected = '';
      // 40 个字、每列 20 个，共两列。
      final text = List.generate(40, (i) => String.fromCharCode(0x4e00 + i))
          .join();
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: TapAwareSelection(
              onTap: () {},
              verticalWriting: true,
              mirroredColumns: mirrored,
              textFilter: (value) => selected = value,
              child: Center(
                child: SizedBox(
                  height: 400,
                  child: Transform.flip(
                    flipX: mirrored,
                    child: RotatedBox(
                      quarterTurns: 1,
                      child: VerticalText(
                        mirrored: mirrored,
                        span: TextSpan(
                          text: text,
                          style: const TextStyle(fontSize: 20, height: 2),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final rect = tester.getRect(find.byType(VerticalText));
      expect(rect.size, const Size(120, 400));
      final firstColumn = mirrored ? rect.left + 20 : rect.right - 20;
      await tester.longPressAt(Offset(firstColumn, rect.top + 50));
      await tester.pumpAndSettle();
      expect(selected, isNotEmpty);
      expect(selected.length, lessThan(40));

      final before = selected;
      final handles = find.descendant(
        of: find.byType(CompositedTransformFollower),
        matching: find.byType(RawGestureDetector),
      );
      // 依次是菜单的三个按钮、起点手柄、终点手柄（各有内外两层）。
      final end = tester.getCenter(handles.at(5));
      final gesture = await tester.startGesture(end);
      // 先沿列往下拖三个字。
      for (var i = 0; i < 6; i++) {
        await gesture.moveBy(const Offset(0, 10));
        await tester.pump();
      }
      final down = selected;
      expect(down.length, greaterThan(before.length));
      expect(down.length, lessThan(before.length + 6));
      // 再往第二列拖。
      for (var i = 0; i < 4; i++) {
        await gesture.moveBy(Offset(mirrored ? 10 : -10, 0));
        await tester.pump();
      }
      expect(selected.length, closeTo(down.length + 20, 1));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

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
      // 选取范围在下一帧才登记好。
      await tester.pump();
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

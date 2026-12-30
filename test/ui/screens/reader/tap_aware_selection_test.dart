import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/ui/screens/reader/reader_screen.dart';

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
}

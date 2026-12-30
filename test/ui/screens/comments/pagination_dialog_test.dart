import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/ui/screens/comments/pagination_dialog.dart';

void main() {
  Future<List<int>> pump(
    WidgetTester tester, {
    required int page,
    required int total,
  }) async {
    final selected = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: PageIndicatorButton(
            page: page,
            totalPages: total,
            onPageSelected: selected.add,
          ),
        ),
      ),
    );
    return selected;
  }

  testWidgets('点页码弹出列表，当前页可见，选中后回调', (tester) async {
    final selected = await pump(tester, page: 60, total: 100);
    await tester.tap(find.text('第 60/100 页'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await tester.tap(find.text('61'));
    await tester.pumpAndSettle();
    expect(selected, [61]);
    expect(find.byType(PaginationDialog), findsNothing);
  });

  testWidgets('点空白处关闭列表不跳页', (tester) async {
    final selected = await pump(tester, page: 1, total: 3);
    await tester.tap(find.byType(PageIndicatorButton));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(selected, isEmpty);
  });
}

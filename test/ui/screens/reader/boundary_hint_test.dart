import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/ui/screens/reader/boundary_pull.dart';

void main() {
  Future<void> pump(
    WidgetTester tester, {
    required bool next,
    required bool canSwitch,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ChapterBoundaryHint(
            horizontal: true,
            next: next,
            rtl: false,
            phase: BoundaryPullPhase.dragging,
            ready: false,
            canSwitch: canSwitch,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('最后一章不再提示进入下一章', (tester) async {
    await pump(tester, next: true, canSwitch: false);
    final text = tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data ?? '')
        .join();
    expect(text, '已经是最后一章了');
    expect(find.text('下一章'), findsNothing);
  });

  testWidgets('第一章不再提示进入上一章', (tester) async {
    await pump(tester, next: false, canSwitch: false);
    final text = tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data ?? '')
        .join();
    expect(text, '已经是第一章了');
    expect(find.text('上一章'), findsNothing);
  });
}

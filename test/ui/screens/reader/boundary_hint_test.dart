import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/ui/screens/reader/boundary_pull.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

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

  Future<void> pumpPhase(
    WidgetTester tester,
    BoundaryPullPhase phase, {
    bool reduceMotion = false,
    Locale locale = const Locale('zh'),
  }) =>
      tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: reduceMotion),
            child: child!,
          ),
          home: Scaffold(
            body: ChapterBoundaryHint(
              horizontal: false,
              next: true,
              rtl: false,
              phase: phase,
              ready: phase == BoundaryPullPhase.committed,
              canSwitch: true,
            ),
          ),
        ),
      );

  testWidgets('正在切换时显示加载图标，不再显示箭头', (tester) async {
    await pumpPhase(tester, BoundaryPullPhase.dragging);
    expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
    expect(find.text('上拉进入下一章'), findsOneWidget);
    expect(find.byType(AppLoadingIndicator), findsNothing);

    await pumpPhase(tester, BoundaryPullPhase.committed);
    expect(find.byIcon(Icons.arrow_downward_rounded), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('正在切换'), findsOneWidget);
  });

  testWidgets('无动画模式下加载图标是静止的沙漏', (tester) async {
    await pumpPhase(
      tester,
      BoundaryPullPhase.committed,
      reduceMotion: true,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.hourglass_empty_rounded), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('英文提示的词之间有空格', (tester) async {
    await pumpPhase(
      tester,
      BoundaryPullPhase.dragging,
      locale: const Locale('en'),
    );
    expect(find.text('Pull up for next chapter'), findsOneWidget);
  });
}

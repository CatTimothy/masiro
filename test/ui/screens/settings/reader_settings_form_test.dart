import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/reader_paper.dart';
import 'package:masiro/ui/screens/settings/reader_settings_form.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late ReaderSettings settings;

  Future<void> pump(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
    settings = const ReaderSettings(direction: ReaderDirection.horizontalLtr);
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setState) => ReaderSettingsForm(
                fontSize: 18,
                settings: settings,
                paper: ReaderPaper.load(),
                onFontSizeChanged: (_) {},
                onSettingsChanged: (next) => setState(() => settings = next),
                onPaperChanged: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('分类顺序固定，字体/其他/翻页动画默认收起', (tester) async {
    await pump(tester);
    final tops = [
      for (final title in ['文字大小', '间距', '阅读方向', '背景', '字体', '其他'])
        tester.getTopLeft(find.text(title)).dy,
    ];
    expect(tops, [...tops]..sort());

    expect(find.text('行高'), findsOneWidget);
    expect(find.text('上下滚动'), findsOneWidget);
    expect(find.text('跟随主题'), findsOneWidget);
    expect(find.text('系统默认'), findsNothing);
    expect(find.byType(SwitchListTile), findsOneWidget);

    await tester.tap(find.text('字体'));
    await tester.pumpAndSettle();
    expect(find.text('系统默认'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('行高是间距的第一项，拖动后回传新值', (tester) async {
    await pump(tester);
    expect(
      tester.getTopLeft(find.text('行高')).dy,
      lessThan(tester.getTopLeft(find.text('左右留白')).dy),
    );
    // 第 0 个滑块是文字大小，第 1 个是行高。
    await tester.drag(find.byType(Slider).at(1), const Offset(400, 0));
    await tester.pumpAndSettle();
    expect(settings.lineHeight, 2.5);
    expect(settings.horizontalMargin, 20);
  });

  testWidgets('点选阅读方向会回传', (tester) async {
    await pump(tester);
    await tester.tap(find.text('上下滚动'));
    await tester.pumpAndSettle();
    expect(settings.direction, ReaderDirection.vertical);
    expect(find.text('翻页动画'), findsNothing);
  });
}

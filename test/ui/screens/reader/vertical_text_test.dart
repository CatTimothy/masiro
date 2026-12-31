import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/chapter_search.dart';
import 'package:masiro/misc/reader_paper.dart';
import 'package:masiro/misc/render.dart';
import 'package:masiro/tts/tts_content.dart';
import 'package:masiro/ui/screens/reader/ruby_text.dart';
import 'package:masiro/ui/screens/reader/vertical_text.dart';
import 'package:masiro/ui/screens/settings/reader_settings_form.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('汉字与句读正立，括号、破折号、西文跟着列转', () {
    for (final char in '漢あア한。，、；：！？Ａ１　①😀'.runes) {
      expect(isUprightInVertical(char), isTrue, reason: String.fromCharCode(char));
    }
    for (final char in '「」『』（）《》【】ー—…～Aa1.'.runes) {
      expect(
        isUprightInVertical(char),
        isFalse,
        reason: String.fromCharCode(char),
      );
    }
  });

  testWidgets('转正不改变排版、不丢字，点句仍能定位', (tester) async {
    const text = '「汉字」与 English，还有注音😀。汉字汉字汉字汉字汉字';
    final element = TextContent(
      text: text,
      notes: const [RubyNote(start: 1, end: 3, note: 'かんじ')],
    );
    int? tapped;
    Widget app({required bool vertical}) => MaterialApp(
          home: Material(
            child: Center(
              child: SizedBox(
                width: 200,
                height: 200,
                child: RotatedBox(
                  quarterTurns: 1,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: LinkedRubyText(
                      element: element,
                      elementIndex: 0,
                      style: const TextStyle(fontSize: 20, height: 1.5),
                      vertical: vertical,
                      onTtsTapPosition: (_, offset) => tapped = offset,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
    await tester.pumpWidget(app(vertical: false));
    final plain = tester.getSize(find.byType(LinkedRubyText));
    await tester.pumpWidget(app(vertical: true));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(LinkedRubyText)), plain);
    expect(find.text(text, findRichText: true), findsOneWidget);
    // 第一列在最右边，第三个字从上往下数。
    final area = tester.getRect(
      find.ancestor(
        of: find.byType(RotatedBox),
        matching: find.byType(SizedBox),
      ).first,
    );
    await tester.tapAt(Offset(area.right - 25, area.top + 45));
    expect(tapped, 2);
  });

  testWidgets('连续的正立字合成一段绘制，不逐字绘制', (tester) async {
    // 100 个字、每列 10 个：10 列，加底层文字一次。
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 400,
            height: 200,
            child: RotatedBox(
              quarterTurns: 1,
              child: VerticalText(
                span: TextSpan(
                  text: '汉' * 100,
                  style: const TextStyle(fontSize: 20, height: 1.5),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(
      find.byType(VerticalText),
      paintsExactlyCountTimes(#drawParagraph, 11),
    );
  });

  testWidgets('选直排会切到从右往左翻页；上下滚动时不生效', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
    var settings = const ReaderSettings();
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
    await tester.ensureVisible(find.text('竖排'));
    await tester.tap(find.text('竖排'));
    await tester.pumpAndSettle();
    expect(settings.isVerticalWriting, isTrue);
    expect(settings.direction, ReaderDirection.horizontalRtl);

    // 直排时上下滚动不可选，两个左右方向都可选。
    ChoiceChip chip(String label) =>
        tester.widget(find.widgetWithText(ChoiceChip, label));
    expect(chip('上下滚动').onSelected, isNull);
    await tester.tap(find.text('左右翻页（从左往右）'));
    await tester.pumpAndSettle();
    expect(settings.isVerticalWriting, isTrue);
    expect(settings.direction, ReaderDirection.horizontalLtr);

    // 切回横排后恢复。
    await tester.tap(find.text('左右翻页（从右往左）'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('横排'));
    await tester.pumpAndSettle();
    expect(settings.direction, ReaderDirection.horizontalLtr);
    expect(chip('上下滚动').onSelected, isNotNull);
    await tester.tap(find.text('竖排'));
    await tester.pumpAndSettle();

    final prefs = PreferencesRepository();
    await prefs.saveReaderSettings(settings, previous: const ReaderSettings());
    expect(prefs.loadReaderSettings().isVerticalWriting, isTrue);
    expect(
      settings.copyWith(direction: ReaderDirection.vertical).isVerticalWriting,
      isFalse,
    );
  });

  test('直排时半角英文、数字、标点换成全角，网址不变，长度不变', () {
    for (final (source, expected) in [
      ('你好,真的?是!好.', '你好，真的？是！好。'),
      ('说:嗯;好', '说：嗯；好'),
      ('等...嗯', '等···嗯'),
      ('Hello, ok? 3.14', 'Ｈｅｌｌｏ， ｏｋ？ ３．１４'),
      ('看https://a.com/?q=1 吧', '看https://a.com/?q=1 吧'),
      ('他说“你好”‘嗯’', '他说『你好』「嗯」'),
      ('I don’t “know”', 'Ｉ ｄｏｎ＇ｔ “ｋｎｏｗ”'),
      ('有12人，涨50%', '有12人，涨50％'),
      ('２２号，2026年12月，A12', '22号，２０２６年12月，Ａ１２'),
    ]) {
      expect(toVerticalPunctuation(source), expected);
      expect(expected.length, source.length);
    }
  });

  test('只有单独的两位数并排放进一格', () {
    List<String> pairs(String text) => [
          for (final range in sideBySideRanges(text))
            text.substring(range.start, range.end),
        ];
    expect(pairs('22号的12:30，涨50%'), ['22', '12', '30', '50']);
    expect(pairs('5号、100人、2026年、3.14、10,000、A12、12th'), isEmpty);
    expect(pairs('https://a.com/22 吧'), isEmpty);
  });

  test('直排的英文和数字：搜索、朗读、复制仍按原写法', () {
    final content = applyVerticalPunctuation(
      ChapterContent(elements: [TextContent(text: '在2026年，说OK，圆周率3.14')]),
    );
    expect(findChapterSearchHits(content, '2026'), hasLength(1));
    expect(findChapterSearchHits(content, '3.14'), hasLength(1));
    expect(
      ttsSegmentsForContent(content).map((segment) => segment.text).join(),
      allOf(contains('2026年，说OK'), contains('3.14')),
    );
    expect(restoreHalfWidth('涨５０％，好！'), '涨50%，好！');
  });

  testWidgets('两位数并排：整组正立画在列正中，占一格宽', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          color: Colors.white,
          child: Center(
            child: RepaintBoundary(
              key: key,
              child: const SizedBox(
                width: 60,
                height: 120,
                child: RotatedBox(
                  quarterTurns: 1,
                  child: VerticalText(
                    span: TextSpan(
                      text: '22',
                      style: TextStyle(
                        fontSize: 20,
                        height: 1.5,
                        color: Colors.black,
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
    final ink = await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final data = (await image.toByteData())!;
      var rect = Rect.zero;
      for (var y = 0; y < image.height; y++) {
        for (var x = 0; x < image.width; x++) {
          if (data.getUint8((y * image.width + x) * 4 + 3) > 128) {
            final dot = Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1);
            rect = rect == Rect.zero ? dot : rect.expandToInclude(dot);
          }
        }
      }
      image.dispose();
      return rect;
    });
    // 测试字体每字 20 像素宽：两个字压进 24 像素，高度仍是一个字。
    expect(ink!.width, closeTo(24, 2));
    expect(ink.height, closeTo(20, 2));
  });

  testWidgets('标点按笔迹摆放：都落在列正中', (tester) async {
    final key = GlobalKey();
    // 测试字体每个字都是实心方块，量出来的中心就是方块中心。
    Future<Rect> ink(String mark) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 100,
                height: 100,
                child: RotatedBox(
                  quarterTurns: 1,
                  child: Center(
                    child: VerticalText(
                      span: TextSpan(
                        text: mark,
                        style: const TextStyle(
                          fontSize: 40,
                          height: 1,
                          color: Color(0xFF000000),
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
      // 等量好并重画。
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      return (await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final data = (await image.toByteData())!;
        var rect = Rect.zero;
        for (var y = 0; y < 100; y++) {
          for (var x = 0; x < 100; x++) {
            if (data.getUint8((y * 100 + x) * 4 + 3) > 128) {
              final pixel = Rect.fromLTWH(x * 1.0, y * 1.0, 1, 1);
              rect = rect.isEmpty ? pixel : rect.expandToInclude(pixel);
            }
          }
        }
        return rect;
      }))!;
    }

    final center = (await ink('！')).center;
    final period = (await ink('。')).center;
    expect((period - center).distance, lessThan(1.5));
    final ellipsis = (await ink('…')).center;
    expect(ellipsis.dx, moreOrLessEquals(center.dx, epsilon: 1.5));
  });

  testWidgets('可选字时鼠标指针是直排的 I', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SelectionArea(
          child: Center(
            child: RotatedBox(
              quarterTurns: 1,
              child: VerticalText(
                span: TextSpan(text: '汉字', style: TextStyle(fontSize: 20)),
              ),
            ),
          ),
        ),
      ),
    );
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(
      location: tester.getCenter(find.byType(VerticalText)),
    );
    await tester.pump();
    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.verticalText,
    );
  });
}

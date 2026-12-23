import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/reader_paper.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
  });

  test('阅读方向：默认上下滚动，可写可读', () async {
    final preferences = PreferencesRepository();
    expect(preferences.readerDirection, 'vertical');

    await preferences.setReaderDirection('horizontalLtr');
    expect(preferences.readerDirection, 'horizontalLtr');
    expect(
      ReaderDirection.fromName(preferences.readerDirection).isHorizontal,
      isTrue,
    );
  });

  test('仅本书生效的方向：写入后可读，清除后回落到全局', () async {
    final preferences = PreferencesRepository();
    await preferences.setReaderDirection('horizontalRtl');
    await preferences.setReaderDirectionForNovel(42, 'vertical');

    expect(preferences.readerDirectionForNovel(42), 'vertical');
    expect(preferences.readerDirection, 'horizontalRtl');

    await preferences.setReaderDirectionForNovel(42, null);
    expect(preferences.readerDirectionForNovel(42), isNull);
    expect(preferences.readerDirection, 'horizontalRtl');
  });

  test('连续翻章默认开启，可关闭', () async {
    final preferences = PreferencesRepository();
    expect(preferences.autoNextChapter, isTrue);

    await preferences.setAutoNextChapter(false);
    expect(preferences.autoNextChapter, isFalse);
  });

  test('显示原文空白默认关闭，可开启', () async {
    final preferences = PreferencesRepository();
    expect(preferences.showOriginalBlank, isFalse);

    await preferences.setShowOriginalBlank(true);
    expect(preferences.showOriginalBlank, isTrue);
  });

  test('左右/上下留白默认可读写', () async {
    final preferences = PreferencesRepository();
    expect(preferences.readerMarginH, 20);
    expect(preferences.readerMarginV, 12);

    await preferences.setReaderMarginH(45);
    await preferences.setReaderMarginV(45);
    expect(preferences.readerMarginH, 45);
    expect(preferences.readerMarginV, 45);
  });

  test('翻页时固定背景图案默认关闭，纸张配置可保存', () async {
    expect(ReaderPaper.load().fixedTurnBackground, isFalse);

    final next = ReaderPaper.load().copyWith(fixedTurnBackground: true);
    await next.save();

    expect(ReaderPaper.load().fixedTurnBackground, isTrue);
  });
}

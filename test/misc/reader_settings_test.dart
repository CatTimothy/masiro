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

  test('阅读设置整体读写：行高默认不变，仅本作品的方向不影响全局', () async {
    final preferences = PreferencesRepository();
    await preferences.setReaderDirection('vertical');
    await preferences.setReaderDirectionForNovel(7, null);
    final before = preferences.loadReaderSettings(novelId: 7);
    expect(before.lineHeight, readerDefaultLineHeight);
    expect(before.perNovel, isFalse);
    expect(before.autoDownloadRead, isTrue);
    expect(before.longPressImage, isTrue);

    final next = before.copyWith(
      lineHeight: 1.8,
      autoDownloadRead: false,
      direction: ReaderDirection.horizontalRtl,
      perNovel: true,
    );
    await preferences.saveReaderSettings(next, previous: before, novelId: 7);
    expect(preferences.loadReaderSettings(novelId: 7), next);
    expect(
      preferences.loadReaderSettings().direction,
      ReaderDirection.vertical,
    );

    // 关掉「仅对本作品生效」：清除单独设置，方向写回全局。
    final global = next.copyWith(perNovel: false);
    await preferences.saveReaderSettings(global, previous: next, novelId: 7);
    expect(preferences.readerDirectionForNovel(7), isNull);
    expect(
      preferences.loadReaderSettings().direction,
      ReaderDirection.horizontalRtl,
    );
  });

  test('翻页时固定背景图案默认关闭，纸张配置可保存', () async {
    expect(ReaderPaper.load().fixedTurnBackground, isFalse);

    final next = ReaderPaper.load().copyWith(fixedTurnBackground: true);
    await next.save();

    expect(ReaderPaper.load().fixedTurnBackground, isTrue);
  });
}

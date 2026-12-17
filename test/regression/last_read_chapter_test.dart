import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
  });

  test('本地上次读到按用户和作品隔离，下载前固定不覆盖已有进度', () async {
    final prefs = PreferencesRepository();
    expect(prefs.lastReadChapterForNovel(1, 70), isNull);

    await prefs.setLastReadChapterIfAbsent(1, 70, 76091);
    expect(prefs.lastReadChapterForNovel(1, 70), 76091);
    expect(prefs.lastReadChapterForNovel(2, 70), isNull);
    expect(prefs.lastReadChapterForNovel(1, 71), isNull);

    // 后续下载准备阶段不会把已读的 76091 覆盖成下载章节 40237。
    await prefs.setLastReadChapterIfAbsent(1, 70, 40237);
    expect(prefs.lastReadChapterForNovel(1, 70), 76091);

    // 用户实际打开阅读页时更新。
    await prefs.setLastReadChapter(1, 70, 40237);
    expect(prefs.lastReadChapterForNovel(1, 70), 40237);

    // 0 也要能和「没有记录」区分开。
    await prefs.setLastReadChapterIfAbsent(1, 72, 0);
    expect(prefs.lastReadChapterForNovel(1, 72), 0);
  });
}

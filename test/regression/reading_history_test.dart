import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
  });

  test('新增历史放到最前', () async {
    final prefs = PreferencesRepository();
    await prefs.addReadingHistory(novelId: 1, title: 'A', coverUrl: 'http://a');
    await prefs.addReadingHistory(novelId: 2, title: 'B', coverUrl: 'http://b');

    final history = prefs.readingHistory;
    expect(history.length, 2);
    expect(history.first['novelId'], 2);
  });

  test('同一本书不重复，只提前', () async {
    final prefs = PreferencesRepository();
    await prefs.addReadingHistory(novelId: 1, title: 'A', coverUrl: 'http://a');
    await prefs.addReadingHistory(novelId: 2, title: 'B', coverUrl: 'http://b');
    await prefs.addReadingHistory(novelId: 1, title: 'A', coverUrl: 'http://a');

    final history = prefs.readingHistory;
    expect(history.length, 2);
    expect(history.first['novelId'], 1);
  });

  test('最多保留 50 条', () async {
    final prefs = PreferencesRepository();
    for (var i = 1; i <= 60; i++) {
      await prefs.addReadingHistory(
        novelId: i,
        title: 'N$i',
        coverUrl: 'http://c$i',
      );
    }
    expect(prefs.readingHistory.length, 50);
    expect(prefs.readingHistory.first['novelId'], 60);
  });

  test('清空后为空', () async {
    final prefs = PreferencesRepository();
    await prefs.addReadingHistory(novelId: 1, title: 'A', coverUrl: 'http://a');
    await prefs.clearReadingHistory();
    expect(prefs.readingHistory, isEmpty);
  });

  test('自动签到默认开启', () {
    expect(PreferencesRepository().autoSignIn, isTrue);
  });

  test('连按两次退出默认开启', () {
    expect(PreferencesRepository().doubleBackToExit, isTrue);
  });
}

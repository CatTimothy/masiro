import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/update_checker.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/responsive.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('极端宽度（破坏性）', () {
    test('宽度为 0 / 负数时仍返回安全列数', () {
      expect(homeGridColumns(0), 3);
      expect(homeGridColumns(-100), 3);
      expect(listGridColumns(0), 1);
      expect(listGridColumns(-100), 1);
    });

    test('超宽屏不会无限增加列数', () {
      expect(homeGridColumns(99999), 7);
      expect(listGridColumns(99999), 4);
    });
  });

  group('版本号异常输入（破坏性）', () {
    test('空字符串与非数字不会崩溃', () {
      expect(UpdateChecker.isNewer('', '0.9.113'), isFalse);
      expect(UpdateChecker.isNewer('abc', '0.9.113'), isFalse);
      expect(UpdateChecker.isNewer('1.0.0', ''), isTrue);
    });

    test('多段版本只比较前三段', () {
      expect(UpdateChecker.isNewer('1.2.3.4', '1.2.3'), isFalse);
      expect(UpdateChecker.isNewer('1.2.4.0', '1.2.3'), isTrue);
    });
  });

  group('阅读历史异常数据（破坏性）', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await PreferencesRepository.init();
    });

    test('存储里是损坏 JSON 时返回空列表而不是崩溃', () async {
      SharedPreferences.setMockInitialValues({
        'reading_history': '{not-json',
      });
      await PreferencesRepository.init();
      expect(PreferencesRepository().readingHistory, isEmpty);
    });

    test('连续快速写入同一本书不会产生重复项', () async {
      final prefs = PreferencesRepository();
      for (var i = 0; i < 20; i++) {
        await prefs.addReadingHistory(
          novelId: 7,
          title: '同一本',
          coverUrl: 'http://c',
        );
      }
      expect(prefs.readingHistory.length, 1);
    });

    test('超长标题不影响记录', () async {
      final prefs = PreferencesRepository();
      await prefs.addReadingHistory(
        novelId: 1,
        title: 'A' * 500,
        coverUrl: 'http://c',
      );
      expect(prefs.readingHistory.first['title'], 'A' * 500);
    });
  });
}

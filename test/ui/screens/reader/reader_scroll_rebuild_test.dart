import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/database/dao/user_dao.dart';
import 'package:masiro/data/database/entity/user_entity.dart';
import 'package:masiro/data/repository/app_configuration_repository.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/app_configuration.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/chapter_record.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/data/repository/model/reading_mode.dart';
import 'package:masiro/data/repository/model/user.dart';
import 'package:masiro/data/repository/novel_record_repository.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/ui/screens/reader/chapter_content_scroll.dart';
import 'package:masiro/ui/screens/reader/reader_progress.dart';
import 'package:masiro/ui/screens/reader/reader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeMasiro extends Fake implements MasiroRepository {
  @override
  Future<ChapterDetail> getChapterDetail(int novelId, int chapterId) async =>
      ChapterDetail(
        chapterId: chapterId,
        title: '第一章',
        content: ChapterContent(
          elements: [
            for (var i = 0; i < 80; i++)
              TextContent(text: '第$i段。${'内容' * 60}'),
          ],
        ),
        textContent: '',
        csrfToken: '',
        volumes: const [],
        paymentInfo: null,
      );
}

class _FakeUser extends Fake implements User {
  @override
  int get userId => 1;
}

class _FakeUsers extends Fake implements UserRepository {
  @override
  Future<User?> getCurrentUser() async => _FakeUser();
}

class _FakeUserDao extends Fake implements UserDao {
  @override
  Future<UserEntity?> getCurrentUser() async => null;
}

class _FakeRecords extends Fake implements NovelRecordRepository {
  @override
  Future<ChapterRecord?> findChapterRecord(
    int userId,
    int chapterId,
    ReadingMode readingMode,
  ) async =>
      null;

  @override
  Future<int> putChapterRecord(ChapterRecord record) async => 1;
}

class _FakeConfig extends Fake implements AppConfigurationRepository {
  @override
  Future<AppConfiguration> getAppConfiguration() async =>
      const AppConfiguration(
        id: 1,
        dbVersion: 1,
        themeMode: ThemeMode.light,
        themeColor: 0xFF2196F3,
        fontSize: 18,
      );
}

/// 阅读页每次整页重建都会写一条 `reader-frame`（debug 下），用它计数。
class _FrameCounter extends LogOutput {
  int frames = 0;

  @override
  void output(OutputEvent event) {
    frames += event.lines.where((l) => l.contains('reader-frame:')).length;
  }
}

void main() {
  late Directory support;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
    support = await Directory.systemTemp.createTemp('masiro_scroll_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => support.path,
    );
  });

  tearDownAll(() => support.delete(recursive: true));
  tearDown(() => getIt.reset());

  testWidgets('上下模式滚动时不重建整个阅读页，进度条仍会更新', (tester) async {
    final counter = _FrameCounter();
    await PreferencesRepository().saveReaderSettings(
      const ReaderSettings(
        direction: ReaderDirection.vertical,
        autoDownloadRead: false,
      ),
      previous: PreferencesRepository().loadReaderSettings(),
    );
    getIt
      ..registerSingleton<Logger>(
        Logger(
          filter: ProductionFilter(),
          printer: SimplePrinter(),
          output: counter,
        ),
      )
      ..registerSingleton<MasiroRepository>(_FakeMasiro())
      ..registerSingleton<UserRepository>(_FakeUsers())
      ..registerSingleton<UserDao>(_FakeUserDao())
      ..registerSingleton<NovelRecordRepository>(_FakeRecords())
      ..registerSingleton<AppConfigurationRepository>(_FakeConfig());

    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ReaderScreen(novelId: 1, chapterId: 1),
      ),
    );
    final body = find.byType(ChapterContentScroll);
    for (var i = 0; i < 100 && body.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(body, findsOneWidget);
    await tester.pump(const Duration(seconds: 1));

    double progress() => tester
        .widget<ReaderProgressBar>(
          find.byType(ReaderProgressBar, skipOffstage: false).first,
        )
        .ratio;
    final progressBefore = progress();
    counter.frames = 0;

    final gesture = await tester.startGesture(tester.getCenter(body));
    for (var i = 0; i < 25; i++) {
      await gesture.moveBy(const Offset(0, -60));
      await tester.pump(const Duration(milliseconds: 10));
    }
    debugPrint('full-page rebuilds during scroll: ${counter.frames}');
    expect(progress(), greaterThan(progressBefore));
    expect(counter.frames, 0);

    await gesture.up();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });
}

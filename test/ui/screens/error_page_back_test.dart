import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/database/dao/user_dao.dart';
import 'package:masiro/data/database/entity/user_entity.dart';
import 'package:masiro/data/repository/app_configuration_repository.dart';
import 'package:masiro/data/repository/favorites_repository.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';
import 'package:masiro/data/repository/novel_record_repository.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/ui/screens/novel/novel_screen.dart';
import 'package:masiro/ui/screens/reader/reader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 请求一直挂起，直到测试调用 [fail] 返回 503。
class _FakeMasiroRepository extends Fake implements MasiroRepository {
  final _gate = Completer<void>();

  void fail() {
    _gate.complete();
  }

  Future<Never> _respond() async {
    await _gate.future;
    final options = RequestOptions(path: '/');
    throw DioException.badResponse(
      statusCode: 503,
      requestOptions: options,
      response: Response<void>(requestOptions: options, statusCode: 503),
    );
  }

  @override
  Future<ChapterDetail> getChapterDetail(int novelId, int chapterId) =>
      _respond();

  @override
  Future<NovelDetail> getNovelDetail(int novelId) =>
      _respond();
}

class _FakeFavorites extends Fake implements FavoritesRepository {}

class _FakeUsers extends Fake implements UserRepository {}

class _FakeUserDao extends Fake implements UserDao {
  @override
  Future<UserEntity?> getCurrentUser() async => null;
}

class _FakeRecords extends Fake implements NovelRecordRepository {}

class _FakeConfig extends Fake implements AppConfigurationRepository {}

void main() {
  late _FakeMasiroRepository repository;
  late Directory support;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
    support = await Directory.systemTemp.createTemp('masiro_error_back_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => support.path,
    );
  });

  tearDownAll(() => support.delete(recursive: true));

  setUp(() {
    repository = _FakeMasiroRepository();
    getIt
      ..registerSingleton<Logger>(Logger(level: Level.off))
      ..registerSingleton<MasiroRepository>(repository)
      ..registerSingleton<FavoritesRepository>(_FakeFavorites())
      ..registerSingleton<UserRepository>(_FakeUsers())
      ..registerSingleton<UserDao>(_FakeUserDao())
      ..registerSingleton<NovelRecordRepository>(_FakeRecords())
      ..registerSingleton<AppConfigurationRepository>(_FakeConfig());
  });

  tearDown(() => getIt.reset());

  // 页面加载途中有真实文件读取，需要让真实事件循环走几轮。
  Future<void> pumpUntil(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(finder, findsOneWidget);
    // 等转场动画结束。
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> open(WidgetTester tester, Widget screen) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, __) => const Text('main page')),
        GoRoute(path: '/target', builder: (_, __) => screen),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    );
    unawaited(router.push('/target'));
    await pumpUntil(tester, find.byType(BackButton));
    expect(find.text('main page'), findsNothing);
  }

  final screens = <String, Widget Function()>{
    '阅读页': () => const ReaderScreen(novelId: 1, chapterId: 1),
    '小说详情': () => const NovelScreen(novelId: 1),
  };

  for (final MapEntry(key: name, value: build) in screens.entries) {
    testWidgets('$name加载失败（503）时可以点返回退出', (tester) async {
      await open(tester, build());
      repository.fail();
      await pumpUntil(tester, find.text('服务器出错了，请稍后重试'));

      await tester.tap(find.byType(BackButton));
      await pumpUntil(tester, find.text('main page'));
      expect(find.byType(BackButton), findsNothing);
    });

    testWidgets('$name加载中可以点返回退出', (tester) async {
      await open(tester, build());

      await tester.tap(find.byType(BackButton));
      await pumpUntil(tester, find.text('main page'));
      expect(find.byType(BackButton), findsNothing);
    });
  }
}

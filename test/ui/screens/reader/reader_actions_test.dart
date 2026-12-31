import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/database/dao/user_dao.dart';
import 'package:masiro/data/database/entity/user_entity.dart';
import 'package:masiro/data/repository/app_configuration_repository.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/app_configuration.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/chapter_record.dart';
import 'package:masiro/data/repository/model/comment.dart';
import 'package:masiro/data/repository/model/paged_data.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/data/repository/model/reading_mode.dart';
import 'package:masiro/data/repository/model/user.dart';
import 'package:masiro/data/repository/model/volume.dart';
import 'package:masiro/data/repository/novel_record_repository.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/screens/reader/chapter_content_horizontal.dart';
import 'package:masiro/ui/screens/reader/chapter_content_scroll.dart';
import 'package:masiro/ui/screens/reader/chapter_end_comments.dart';
import 'package:masiro/ui/screens/reader/reader_screen.dart';
import 'package:masiro/ui/widgets/keyboard_navigation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeMasiro extends Fake implements MasiroRepository {
  final likes = <bool>[];
  final commentPages = <int>[];

  @override
  int? get myUserId => 1;

  @override
  Future<int?> ensureMyUserId({int? chapterId, int? novelId}) async => 1;

  @override
  Future<PagedData<Comment>> getChapterComments({
    required int chapterId,
    required int page,
    required int pageSize,
  }) async {
    commentPages.add(page);
    return PagedData(
      data: [
        for (var i = 1; i <= 3; i++)
          Comment(
            id: page * 100 + i,
            novelId: 1,
            chapterId: chapterId,
            userId: 2,
            parentId: 0,
            topId: 0,
            replyUser: 0,
            content: '<p>第$page页评论$i</p>',
            createdAt: DateTime(2026),
            floor: i,
            thumbUp: 0,
            name: '用户',
            avatar: '',
            badges: '',
            replies: const [],
          ),
      ],
      page: page,
      totalCount: 6,
      totalPages: 2,
    );
  }

  @override
  Future<ChapterDetail> getChapterDetail(int novelId, int chapterId) async =>
      ChapterDetail(
        chapterId: chapterId,
        title: '第二话',
        content: ChapterContent(
          elements: [
            HeadingContent(level: 1, text: '第一卷'),
            HeadingContent(level: 2, text: '第二话'),
            for (var i = 0; i < 80; i++)
              TextContent(text: '第$i段。${'内容' * 60}'),
          ],
        ),
        textContent: '',
        csrfToken: '',
        volumes: [
          Volume(
            id: 1,
            title: '第一卷',
            chapters: [
              for (final id in [1, 2])
                Chapter(
                  id: id,
                  novelId: 1,
                  volumeId: 1,
                  title: '第$id话',
                  limitLv: 0,
                  cost: 0,
                  createdTime: DateTime(2026),
                  updatedTime: DateTime(2026),
                ),
            ],
          ),
        ],
        paymentInfo: null,
        likeCount: 5,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #setChapterThumbUp) {
      final up = invocation.namedArguments[#up] as bool;
      likes.add(up);
      return _result(up ? 6 : 5);
    }
    return super.noSuchMethod(invocation);
  }

  Future<({bool ok, bool alreadyDone, int? num, String? msg})> _result(
    int count,
  ) async =>
      (ok: true, alreadyDone: false, num: count, msg: null);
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

void main() {
  late Directory support;
  late _FakeMasiro masiro;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
    support = await Directory.systemTemp.createTemp('masiro_reader_actions');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => support.path,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.qingnovel.masiro/volume'),
      (_) async => null,
    );
  });

  tearDownAll(() => support.delete(recursive: true));
  tearDown(() => getIt.reset());

  Future<void> settle(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(done(), isTrue);
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> showHud(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> open(
    WidgetTester tester, {
    ReaderDirection direction = ReaderDirection.vertical,
    bool verticalWriting = false,
    bool showEndComments = false,
  }) async {
    await PreferencesRepository().saveReaderSettings(
      ReaderSettings(
        direction: direction,
        verticalWriting: verticalWriting,
        autoDownloadRead: false,
        showEndComments: showEndComments,
      ),
      previous: PreferencesRepository().loadReaderSettings(),
    );
    masiro = _FakeMasiro();
    getIt
      ..registerSingleton<Logger>(Logger(level: Level.off))
      ..registerSingleton<MasiroRepository>(masiro)
      ..registerSingleton<UserRepository>(_FakeUsers())
      ..registerSingleton<UserDao>(_FakeUserDao())
      ..registerSingleton<NovelRecordRepository>(_FakeRecords())
      ..registerSingleton<AppConfigurationRepository>(_FakeConfig());
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, __) => const Text('main page')),
        GoRoute(
          path: '/target',
          builder: (_, __) => const ReaderScreen(novelId: 1, chapterId: 2),
        ),
        GoRoute(
          path: RoutePath.novel,
          builder: (_, state) =>
              Text('detail ${(state.extra! as Map)['novelId']}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: FlutterSmartDialog.init(
          builder: (_, child) =>
              KeyboardNavigation(onBack: router.pop, child: child!),
        ),
        routerConfig: router,
      ),
    );
    unawaited(router.push('/target'));
    await settle(
      tester,
      () => find
          .byType(
            direction.isHorizontal
                ? ChapterContentHorizontal
                : ChapterContentScroll,
          )
          .evaluate()
          .isNotEmpty,
    );
    // 呼出顶栏、底栏。
    await showHud(tester);
  }

  testWidgets('不是卷首的章节不显示卷名；系统返回键先确认再退出', (tester) async {
    await open(tester);
    expect(find.text('第一卷'), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('退出阅读'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ReaderScreen), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('退出'));
    await settle(tester, () => find.text('main page').evaluate().isNotEmpty);
    expect(find.byType(ReaderScreen), findsNothing);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('顶栏的返回按钮直接退出，不用确认', (tester) async {
    await open(tester);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await settle(tester, () => find.text('main page').evaluate().isNotEmpty);
    expect(find.text('退出阅读'), findsNothing);
    expect(find.byType(ReaderScreen), findsNothing);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('右上角进小说详情，不用确认', (tester) async {
    await open(tester);
    await tester.tap(find.byIcon(Icons.menu_book_rounded));
    await settle(tester, () => find.text('detail 1').evaluate().isNotEmpty);
    expect(find.byType(ReaderScreen), findsNothing);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('点赞后图标和数字立即更新；没有打赏入口时不显示打赏', (tester) async {
    await open(tester);
    Future<void> expand() async {
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    await expand();
    expect(find.text('打赏'), findsNothing);
    expect(find.text('5'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.thumb_up_alt_outlined));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await expand();
    expect(find.byIcon(Icons.thumb_up_alt_rounded), findsOneWidget);
    expect(find.text('6'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.thumb_up_alt_rounded));
    await tester.pump(const Duration(seconds: 3));
    await expand();
    expect(find.byIcon(Icons.thumb_up_alt_outlined), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(masiro.likes, [true, false]);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('上下模式：章末显示评论，可加载更多，右上角可关闭', (tester) async {
    await open(tester, showEndComments: true);
    expect(masiro.commentPages, isEmpty);
    tester
        .state<ChapterContentScrollState>(find.byType(ChapterContentScroll))
        .seekToRatio(1);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final more = find.text('加载更多评论').hitTestable();
    for (var i = 0; i < 6 && more.evaluate().isEmpty; i++) {
      await tester.drag(
        find.byType(ChapterContentScroll),
        const Offset(0, -400),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(masiro.commentPages, [1]);
    expect(find.textContaining('评论3', findRichText: true), findsOneWidget);

    await tester.tap(find.text('加载更多评论'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(masiro.commentPages, [1, 2]);

    final close = find.descendant(
      of: find.byType(ChapterEndComments),
      matching: find.byIcon(Icons.close_rounded),
    );
    await Scrollable.ensureVisible(tester.element(close), alignment: 0.5);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(close);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ChapterEndComments), findsNothing);
    expect(PreferencesRepository().showEndComments, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
  });

  for (final (name, writing, size) in [
    ('横排', false, const Size(800, 600)),
    ('直排', true, const Size(800, 600)),
    ('直排手机', true, const Size(360, 720)),
  ]) {
    testWidgets('左右模式（$name）：评论接在最后一页正文后面，不另占一页',
        (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(
        tester,
        direction: ReaderDirection.horizontalRtl,
        verticalWriting: writing,
        showEndComments: true,
      );
      final reader = tester.state<ChapterContentHorizontalState>(
        find.byType(ChapterContentHorizontal),
      );
      final pages = reader.ttsPageBoundaries().length;
      reader.seekToPage(pages - 1);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      final comments = find.byType(ChapterEndComments);
      expect(comments.hitTestable(), findsOneWidget);
      expect(
        find.descendant(
          of: comments,
          matching: find.textContaining('评论1', findRichText: true),
        ),
        findsWidgets,
      );
      final last = reader.currentPagePosition();
      expect(last, isNotNull);
      // 同一页上还有正文，评论区只占一部分且留在屏幕内。
      final area = tester.getRect(comments);
      expect((Offset.zero & size).contains(area.topLeft), isTrue);
      expect(area.right, lessThanOrEqualTo(size.width));
      expect(area.bottom, lessThanOrEqualTo(size.height));
      expect(
        area.width * area.height,
        lessThan(size.width * size.height * 0.9),
      );
      expect(tester.takeException(), isNull);

      // 点评论区的空白处不翻页，只收起顶栏、底栏。
      await tester.tapAt(area.centerLeft + const Offset(2, 0));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(reader.currentPagePosition(), last);

      await tester.tap(
        find.descendant(
          of: comments,
          matching: find.byIcon(Icons.close_rounded),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(comments, findsNothing);
      expect(reader.ttsPageBoundaries().length, lessThanOrEqualTo(pages));
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 3));
    });
  }
}

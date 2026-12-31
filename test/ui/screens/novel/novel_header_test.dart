import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';
import 'package:masiro/data/repository/model/user_center.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/approximate_count.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/screens/novel/novel_header.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _header = NovelDetailHeader(
  title: '糖柠之恋',
  author: '夏恋樱火（b站UID是16424592）',
  translators: [],
  type: '原创',
  status: '连载中',
  originalBook: '崩坏学园2',
  brief: '',
  isFavorite: true,
  csrfToken: '',
  coverImg: '',
  tags: ['恋爱喜剧', '百合', '女性主角'],
  comments: 11,
  likes: 716,
  collections: 359,
  views: 1114,
  words: 2810337,
  chapterCount: 117,
  updateTitle: '外传Ⅱ-白夜圣魂～被选中之人的逆命颂歌～ 特典-OC立绘：命运三人组#2',
  updateTime: '2026-11-09 12:17:56',
);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => '/tmp',
    );
  });

  Future<void> pump(
    WidgetTester tester,
    NovelDetailHeader header, {
    double width = 390,
    double textScale = 1,
    Locale locale = const Locale('zh'),
  }) async {
    tester.view
      ..physicalSize = Size(width, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: NovelHeader(
                novelId: 1,
                header: header,
                lastReadChapterTitle: '1-2',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('原创作品显示类型、热度、字数与更新时间', (tester) async {
    await pump(tester, _header);
    for (final text in [
      '原创',
      '连载中',
      '11',
      '716',
      '359',
      '1,114',
      '281万 字 · 共 117 话',
      '2026-11-09 12:17',
      '崩坏学园2',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
  });

  testWidgets('点字数切换大概和详细数字', (tester) async {
    await pump(tester, _header);
    await tester.tap(find.text('281万 字 · 共 117 话'));
    await tester.pump();
    expect(find.text('2,810,337 字 · 共 117 话'), findsOneWidget);
    await tester.tap(find.text('1,114'));
    await tester.pump();
    expect(find.text('281万 字 · 共 117 话'), findsOneWidget);
  });

  test('大概数字：万、亿、K、M', () {
    const cn = Locale('zh');
    const tw = Locale.fromSubtags(
      languageCode: 'zh',
      scriptCode: 'Hant',
      countryCode: 'TW',
    );
    expect(approximateCount(9999, cn), '9,999');
    expect(approximateCount(10000, cn), '1万');
    expect(approximateCount(19999, cn), '1.9万');
    expect(approximateCount(2810337, tw), '281萬');
    expect(approximateCount(123456789, cn), '1.2亿');
    expect(approximateCount(999, const Locale('en')), '999');
    expect(approximateCount(2810337, const Locale('en')), '2.81M');
  });

  testWidgets('翻译作品显示译者；没有的数据不占位', (tester) async {
    await pump(
      tester,
      const NovelDetailHeader(
        title: '书名',
        author: '',
        translators: ['虚数真理'],
        status: '',
        originalBook: '',
        brief: '',
        isFavorite: false,
        csrfToken: '',
        coverImg: '',
        likes: 3,
      ),
    );
    expect(find.text('翻译'), findsOneWidget);
    expect(find.textContaining('虚数真理'), findsOneWidget);
    expect(find.text('点赞'), findsOneWidget);
    expect(find.text('评论'), findsNothing);
    expect(find.text('字数'), findsNothing);
  });

  testWidgets('窄屏、大字号、英文和宽屏都不溢出', (tester) async {
    for (final (width, scale, locale) in [
      (320.0, 2.0, const Locale('en')),
      (390.0, 1.5, const Locale('zh')),
      (900.0, 1.0, const Locale('en')),
    ]) {
      await pump(
        tester,
        _header,
        width: width,
        textScale: scale,
        locale: locale,
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('长按作者、译者进用户主页；找不到用户时提示', (tester) async {
    final masiro = _FakeMasiro();
    getIt
      ..registerSingleton<Logger>(Logger(level: Level.off))
      ..registerSingleton<MasiroRepository>(masiro);
    addTearDown(getIt.reset);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => const Scaffold(
            body: NovelHeader(
              novelId: 1,
              header: NovelDetailHeader(
                title: '书名',
                author: '作者甲（b站UID是1）',
                authorUrl: '/admin/novelIndex?title=&author=x',
                translators: ['译者乙', '路人'],
                translatorUrls: ['/admin/userCenterShow?user_id=9', ''],
                status: '',
                originalBook: '',
                brief: '',
                isFavorite: false,
                csrfToken: '',
                coverImg: '',
              ),
            ),
          ),
        ),
        GoRoute(
          path: RoutePath.userCenter,
          builder: (_, state) =>
              Text('user ${state.uri.queryParameters['user_id']}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: FlutterSmartDialog.init(),
        routerConfig: router,
      ),
    );
    Future<void> longPress(String text, PointerDeviceKind kind) async {
      final gesture = await tester.startGesture(
        tester.getCenter(find.text(text)),
        kind: kind,
      );
      await tester.pump(const Duration(seconds: 1));
      await gesture.up();
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    for (final kind in [PointerDeviceKind.touch, PointerDeviceKind.mouse]) {
      await longPress('作者甲（b站UID是1）', kind);
      expect(find.text('user 7'), findsOneWidget, reason: '$kind');
      router.pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      final searches = masiro.keywords.length;
      await longPress('译者乙', kind);
      expect(find.text('user 9'), findsOneWidget, reason: '$kind');
      expect(masiro.keywords.length, searches);
      router.pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    await longPress('路人', PointerDeviceKind.touch);
    expect(find.text('没有找到「路人」的用户主页'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
  });

  test('按名字找用户：只认同名且资历里有这部作品的', () async {
    final masiro = _FakeMasiro();
    expect(
      await masiro.findUserIdByName('作者甲（b站UID是1）', novelId: 1),
      7,
    );
    expect(masiro.keywords, ['作者甲（b站UID是1）', '作者甲']);
    expect(masiro.checked, [6, 7]);
    expect(await masiro.findUserIdByName('作者', novelId: 1), isNull);
    // 同名但没有参与这部作品。
    expect(await masiro.findUserIdByName('作者甲', novelId: 2), isNull);
  });
}

class _FakeMasiro extends MasiroRepository {
  final keywords = <String>[];
  final checked = <int>[];

  @override
  Future<UserCenterBooks> getUserCenterBooks(int userId) async {
    checked.add(userId);
    return UserCenterBooks(
      translated: const [],
      original: [
        UserCenterBook(id: userId == 7 ? 1 : 99, title: '', original: true),
      ],
    );
  }

  @override
  Future<List<({int id, String name, String? avatar})>> searchUsers(
    String keyword,
  ) async {
    keywords.add(keyword);
    return [
      if ('作者甲乙'.startsWith(keyword)) ...[
        (id: 8, name: '作者甲乙', avatar: null),
        (id: 6, name: '作者甲', avatar: null),
        (id: 7, name: '作者甲', avatar: null),
      ],
    ];
  }
}

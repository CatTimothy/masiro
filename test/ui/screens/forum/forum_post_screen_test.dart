import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/network/forum_parser.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/comment.dart';
import 'package:masiro/data/repository/model/paged_data.dart';
import 'package:masiro/data/repository/model/user.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/ui/screens/forum/forum_giveaway_card.dart';
import 'package:masiro/ui/screens/forum/forum_post_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeMasiro extends Fake implements MasiroRepository {
  _FakeMasiro(this.post);

  final ForumPostDetail post;
  final pages = <int>[];
  int? failPage;

  @override
  int? get myUserId => 1;

  @override
  Future<ForumPostAccess> getForumPostAccess(int postId) async =>
      ForumPostAccess(detail: post);

  @override
  Future<PagedData<Comment>> getPostComments({
    required int postId,
    required int page,
    int pageSize = 10,
    bool onlyAuthor = false,
  }) async {
    pages.add(page);
    if (page == failPage) {
      throw StateError('network');
    }
    return PagedData(
      data: [
        for (var i = 1; i <= 10; i++)
          Comment(
            id: page * 100 + i,
            novelId: 0,
            chapterId: 0,
            userId: 2,
            content: '<p>第$page页第$i条</p>',
            floor: 0,
            createdAt: DateTime(2026),
            parentId: 0,
            topId: 0,
            replyUser: 0,
            badges: '',
            thumbUp: 0,
            replies: const [],
            name: '用户',
            avatar: '',
            postId: 9,
          ),
      ],
      page: page,
      totalCount: 30,
      totalPages: 3,
    );
  }
}

class _FakeUser extends Fake implements User {
  @override
  int get userId => 1;
}

class _FakeUsers extends Fake implements UserRepository {
  @override
  Future<User?> getCurrentUser() async => _FakeUser();
}

ForumPostDetail _post({
  int userId = 2,
  bool canManage = false,
  bool canSetNotice = false,
  ForumGiveaway? giveaway,
}) =>
    ForumPostDetail(
      id: 9,
      forumId: 1,
      title: '标题',
      contentHtml: '<p>正文</p>',
      authorName: '作者',
      authorAvatar: '',
      userId: userId,
      createdAt: null,
      likeCount: 0,
      csrfToken: '',
      canManage: canManage,
      canSetNotice: canSetNotice,
      giveaway: giveaway,
    );

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
    getIt.registerSingleton<UserRepository>(_FakeUsers());
  });
  tearDown(getIt.reset);

  Future<_FakeMasiro> open(
    WidgetTester tester,
    ForumPostDetail post, {
    int? failPage,
  }) async {
    final repository = _FakeMasiro(post)..failPage = failPage;
    getIt.registerSingleton<MasiroRepository>(repository);
    await tester.pumpWidget(
      MaterialApp.router(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, __) => const ForumPostScreen(postId: 9),
            ),
          ],
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    return repository;
  }

  Future<void> scroll(WidgetTester tester, {int times = 1}) async {
    for (var i = 0; i < times; i++) {
      await tester.drag(
        find.byType(CustomScrollView),
        const Offset(0, -500),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('评论滚动到底附近才载入下一页，不重复也不越过最后一页', (tester) async {
    final repository = await open(tester, _post());
    expect(repository.pages, [1]);
    expect(find.textContaining('第1页第1条', findRichText: true), findsOneWidget);

    await scroll(tester, times: 25);
    expect(repository.pages, [1, 2, 3]);
    expect(
      find.textContaining('第3页第10条', findRichText: true),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('下一页载入失败时保留已有评论，点重试继续', (tester) async {
    final repository = await open(tester, _post(), failPage: 2);
    await scroll(tester, times: 12);
    expect(repository.pages, [1, 2]);
    expect(
      find.textContaining('第1页第10条', findRichText: true),
      findsOneWidget,
    );

    repository.failPage = null;
    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(repository.pages.take(3), [1, 2, 2]);
  });

  testWidgets('只显示有权限的操作；撒币信息显示在正文下方', (tester) async {
    await open(
      tester,
      _post(
        userId: 1,
        canManage: true,
        canSetNotice: true,
        giveaway: const ForumGiveaway(
          total: 50000,
          count: 100,
          each: 500,
          rate: 100,
          remaining: 31,
          won: 500,
        ),
      ),
    );
    expect(find.byType(ForumGiveawayCard), findsOneWidget);
    expect(find.text('50,000G'), findsOneWidget);
    expect(find.text('获得 500G'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byIcon(Icons.edit_rounded), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline_rounded), findsNothing);
    expect(find.byIcon(Icons.toll_outlined), findsNothing);
  });

  testWidgets('别人的帖子没有管理权限时不显示设置', (tester) async {
    await open(tester, _post());
    expect(find.byIcon(Icons.tune_rounded), findsNothing);
  });
}

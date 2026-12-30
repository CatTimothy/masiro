import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/bloc/global/user/user_event.dart';
import 'package:masiro/bloc/global/user/user_state.dart';
import 'package:masiro/data/network/post_collection_parser.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/ui/screens/favorites/forum_collection_view.dart';
import 'package:masiro/ui/widgets/cached_content_notice.dart';

class _FakeMasiro implements MasiroRepository {
  final removedForums = <int>[];
  final removedPosts = <int>[];
  bool online = true;

  @override
  Future<PostCollectionData> getPostCollection() async => !online
      ? throw const SocketException('offline')
      : PostCollectionData(
        forums: [
          for (var i = 1; i <= 3; i++)
            ForumCollectionItem(id: i, title: '论坛$i', coverUrl: ''),
        ],
        posts: [
          for (var i = 1; i <= 3; i++)
            PostCollectionItem(
              id: i,
              userId: 1,
              authorName: '作者',
              authorAvatar: '',
              authorLevel: 1,
              timeText: '今天',
              tag: '',
              title: '帖子$i',
              contentHtml: '内容',
              replyCount: 0,
              viewCount: 0,
            ),
        ],
        csrfToken: 'token',
      );

  @override
  Future<({bool ok, String? msg})> setForumFollow({
    required int forumId,
    required bool follow,
    String? csrfToken,
  }) async {
    removedForums.add(forumId);
    return (ok: forumId != 3, msg: null);
  }

  @override
  Future<({bool ok, String? msg})> setPostCollected({
    required int postId,
    required bool collected,
  }) async {
    removedPosts.add(postId);
    return (ok: true, msg: null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeUsers implements UserRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeUserBloc extends Bloc<UserEvent, UserState> implements UserBloc {
  _FakeUserBloc(super.initialState);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeMasiro masiro;
  final key = GlobalKey<ForumCollectionViewState>();

  setUp(() {
    masiro = _FakeMasiro();
    GetIt.instance
      ..registerSingleton<MasiroRepository>(masiro)
      ..registerSingleton<UserRepository>(_FakeUsers());
  });
  tearDown(GetIt.instance.reset);

  Future<Set<int>> pump(
    WidgetTester tester,
    int subTab, {
    Size size = const Size(400, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final bloc = _FakeUserBloc(const UserState());
    addTearDown(bloc.close);
    final selected = <int>{};
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Material(
          child: BlocProvider<UserBloc>.value(
            value: bloc,
            child: StatefulBuilder(
              builder: (context, setState) => ForumCollectionView(
                key: key,
                subTab: subTab,
                selectedIds: selected,
                onToggleSelected: (id) => setState(
                  () => selected.remove(id) ? null : selected.add(id),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return selected;
  }

  testWidgets('断网下拉显示刷新失败并保留列表', (tester) async {
    await pump(tester, 0);
    masiro.online = false;
    await tester.fling(find.text('论坛1'), const Offset(0, 400), 1000);
    final failed = AppLocalizations.of(
      tester.element(find.byType(ForumCollectionView)),
    )!
        .easyRefreshFailedText;
    var shown = false;
    for (var i = 0; i < 40 && !shown; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      shown = find.text(failed).evaluate().isNotEmpty;
    }
    expect(shown, isTrue);
    // 等下拉头收回。
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('论坛1'), findsOneWidget);
    expect(find.byType(CachedContentNotice), findsOneWidget);

    masiro.online = true;
    await tester.tap(find.byType(TextButton));
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(CachedContentNotice), findsNothing);
  });

  final mask = find.byKey(const ValueKey('selected-mask'));

  for (final (subTab, name) in [(0, '论坛'), (1, '帖子')]) {
    for (final size in [const Size(400, 800), const Size(1200, 800)]) {
      testWidgets('$name：长按多选、点击切换、显示遮罩（宽 ${size.width}）', (tester) async {
        final selected = await pump(tester, subTab, size: size);
        final before = tester.getTopLeft(find.text('${name}1'));
        expect(mask, findsNothing);

        await tester.longPress(find.text('${name}1'));
        await tester.pumpAndSettle();
        expect(selected, {1});
        expect(mask, findsOneWidget);
        expect(tester.takeException(), isNull);
        // 进入多选时内容不跳动。
        expect(tester.getTopLeft(find.text('${name}1')), before);

        await tester.tap(find.text('${name}2'));
        await tester.pumpAndSettle();
        expect(selected, {1, 2});
        expect(mask, findsNWidgets(2));

        await tester.tap(find.text('${name}1'));
        await tester.tap(find.text('${name}2'));
        await tester.pumpAndSettle();
        expect(selected, isEmpty);
        expect(mask, findsNothing);
      });
    }

    testWidgets('$name：批量取消收藏后从列表移除', (tester) async {
      await pump(tester, subTab);
      expect(key.currentState!.itemIds, [1, 2, 3]);
      expect(await key.currentState!.removeItem(1), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('${name}1'), findsNothing);
      expect(key.currentState!.itemIds, [2, 3]);
      expect(subTab == 0 ? masiro.removedForums : masiro.removedPosts, [1]);
    });
  }

  testWidgets('取消失败时保留在列表里', (tester) async {
    await pump(tester, 0);
    expect(await key.currentState!.removeItem(3), isFalse);
    await tester.pumpAndSettle();
    expect(find.text('论坛3'), findsOneWidget);
  });
}

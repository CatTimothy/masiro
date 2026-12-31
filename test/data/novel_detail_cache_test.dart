import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/screen/novel/novel_screen_bloc.dart';
import 'package:masiro/bloc/screen/novel/novel_screen_event.dart';
import 'package:masiro/bloc/screen/novel/novel_screen_state.dart';
import 'package:masiro/data/repository/favorites_repository.dart';
import 'package:masiro/data/repository/history_repository.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';
import 'package:masiro/data/repository/model/user.dart';
import 'package:masiro/data/repository/model/volume.dart';
import 'package:masiro/data/repository/novel_detail_cache.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/misc/constant.dart';
import 'package:shared_preferences/shared_preferences.dart';

NovelDetail _detail({String title = '书名', bool favorite = true}) =>
    NovelDetail(
      header: NovelDetailHeader(
        title: title,
        author: '作者',
        authorUrl: '/a',
        translators: const ['译者'],
        status: '连载中',
        originalBook: '原作',
        brief: '简介',
        isFavorite: favorite,
        csrfToken: 'secret-token',
        coverImg: '/c.jpg',
        tags: const ['百合'],
        words: 1234,
        updateTitle: '第一话',
      ),
      volumes: [
        Volume(
          id: 1,
          title: '卷一',
          chapters: [
            Chapter(
              id: 11,
              novelId: 7,
              volumeId: 1,
              title: '第一话',
              limitLv: 2,
              cost: 3,
              createdTime: DateTime(2026),
              updatedTime: DateTime(2026, 2),
            ),
          ],
        ),
      ],
      lastReadChapterId: 11,
    );

class _FakeMasiro implements MasiroRepository {
  CachedNovelDetail? cached;
  NovelDetail? online;
  final saved = <NovelDetail>[];

  @override
  Future<CachedNovelDetail?> getCachedNovelDetail(int novelId) async => cached;

  @override
  Future<NovelDetail> getNovelDetail(int novelId) async =>
      online ?? (throw const SocketException('offline'));

  @override
  Future<void> saveNovelDetailLocally(int novelId, NovelDetail detail) async =>
      saved.add(detail);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFavorites implements FavoritesRepository {
  final tokens = <String>[];

  @override
  Future<void> addToFavorites(int novelId, String csrfToken) async =>
      tokens.add(csrfToken);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeUsers implements UserRepository {
  @override
  Future<User?> getCurrentUser() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory support;

  setUp(() async {
    support = await Directory.systemTemp.createTemp('masiro_detail_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => support.path,
    );
  });
  tearDown(() => support.delete(recursive: true));

  group('存储', () {
    test('完整还原，但不保存会话令牌', () async {
      final store = NovelDetailCacheStore();
      final detail = _detail();
      await store.save(7, detail, userId: 1);
      final loaded = (await store.load(7, userId: 1))!;
      expect(
        loaded.detail,
        detail.copyWith(header: detail.header.copyWith(csrfToken: '')),
      );
      final raw = await File('${support.path}/novel_details/7.json')
          .readAsString();
      expect(raw, isNot(contains('secret-token')));
    });

    test('换账号后不沿用收藏状态和进度', () async {
      final store = NovelDetailCacheStore();
      await store.save(7, _detail(), userId: 1);
      final loaded = (await store.load(7, userId: 2))!;
      expect(loaded.detail.header.isFavorite, isFalse);
      expect(loaded.detail.lastReadChapterId, 0);
      expect(loaded.detail.header.title, '书名');
    });

    test('没有或损坏时返回 null', () async {
      final store = NovelDetailCacheStore();
      expect(await store.load(7, userId: 1), isNull);
      await store.save(7, _detail(), userId: 1);
      await File('${support.path}/novel_details/7.json').writeAsString('{');
      expect(await store.load(7, userId: 1), isNull);
    });

    test('只保留最近的几本，下载过的不清理', () async {
      final store = NovelDetailCacheStore(maxEntries: 2);
      for (var id = 1; id <= 5; id++) {
        await store.save(id, _detail(), userId: 1, keepIds: {1});
        await File('${support.path}/novel_details/$id.json')
            .setLastModified(DateTime(2026, 1, id));
      }
      await store.save(5, _detail(), userId: 1, keepIds: {1});
      expect(await store.exists(1), isTrue);
      expect(await store.exists(2), isFalse);
      expect(await store.exists(4), isTrue);
      expect(await store.exists(5), isTrue);
    });
  });

  group('详情页', () {
    late _FakeMasiro masiro;
    late _FakeFavorites favorites;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await PreferencesRepository.init();
      masiro = _FakeMasiro();
      favorites = _FakeFavorites();
      GetIt.instance
        ..registerSingleton<Logger>(Logger(level: Level.off))
        ..registerSingleton<MasiroRepository>(masiro)
        ..registerSingleton<FavoritesRepository>(favorites)
        ..registerSingleton<UserRepository>(_FakeUsers());
    });
    tearDown(GetIt.instance.reset);

    final cachedDetail = _detail(title: '缓存', favorite: false);
    CachedNovelDetail cached() => CachedNovelDetail(
          detail: cachedDetail.copyWith(
            header: cachedDetail.header.copyWith(csrfToken: ''),
          ),
          savedAt: DateTime(2026, 12),
        );

    Future<List<NovelScreenState>> run(
      List<NovelScreenEvent> events,
    ) async {
      final bloc = NovelScreenBloc(novelId: 7);
      final states = <NovelScreenState>[];
      final subscription = bloc.stream.listen(states.add);
      for (final event in events) {
        bloc.add(event);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await subscription.cancel();
      await bloc.close();
      return states;
    }

    test('先显示缓存，再换成最新内容', () async {
      masiro
        ..cached = cached()
        ..online = _detail(title: '最新');
      final states = await run([NovelScreenRefreshed()]);
      expect(
        states.cast<NovelScreenLoadedState>().map(
              (state) => state.novelDetail.header.title,
            ),
        ['缓存', '最新'],
      );
      expect(states.last, isA<NovelScreenLoadedState>());
      expect((states.last as NovelScreenLoadedState).savedAt, isNull);
    });

    test('断网时停在缓存并带上失败原因', () async {
      masiro.cached = cached();
      final states = await run([NovelScreenRefreshed()]);
      final last = states.last as NovelScreenLoadedState;
      expect(last.novelDetail.header.title, '缓存');
      expect(last.refreshFailure, isNotNull);
      expect(last.savedAt, DateTime(2026, 12));
    });

    test('断网且没有缓存才显示错误页', () async {
      final states = await run([NovelScreenRefreshed()]);
      expect(states.single, isA<NovelScreenErrorState>());
    });

    test('从阅读页回来以本机记录为准，并带上本章已读比例', () async {
      masiro.online = _detail();
      final bloc = NovelScreenBloc(novelId: 7)..add(NovelScreenRefreshed());
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect((bloc.state as NovelScreenLoadedState).chapterProgress, isNull);

      // 听书自动换到了 12，阅读页带回来的还是 11。
      await PreferencesRepository().setLastReadChapter(defaultUserId, 7, 12);
      await HistoryRepository().recordReading(
        userId: defaultUserId,
        novelId: 7,
        chapterId: 12,
        chapterTitle: '第二话',
        horizontal: false,
        progress: 0.4,
        novelTitle: '书名',
        coverUrl: '/c.jpg',
      );
      bloc.add(NovelScreenChapterRead(chapterId: 11));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final state = bloc.state as NovelScreenLoadedState;
      expect(state.novelDetail.lastReadChapterId, 12);
      expect(state.chapterProgress, 0.4);
      await bloc.close();
    });

    test('在缓存上点收藏会先取新的令牌', () async {
      masiro.cached = cached();
      final bloc = NovelScreenBloc(novelId: 7)..add(NovelScreenRefreshed());
      await Future<void>.delayed(const Duration(milliseconds: 100));
      masiro.online = _detail(favorite: false);
      bloc.add(NovelScreenNovelFavorited());
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(favorites.tokens, ['secret-token']);
      final state = bloc.state as NovelScreenLoadedState;
      expect(state.novelDetail.header.isFavorite, isTrue);
      expect(masiro.saved.single.header.isFavorite, isTrue);
      await bloc.close();
    });
  });
}

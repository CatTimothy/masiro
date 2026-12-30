import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_bloc.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_event.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_state.dart';
import 'package:masiro/data/network/masiro_api.dart';
import 'package:masiro/data/repository/favorites_repository.dart';
import 'package:masiro/data/repository/model/failure.dart';
import 'package:masiro/data/repository/model/favorites_order.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/data/repository/model/user.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFavorites implements FavoritesRepository {
  bool online = true;

  @override
  Future<List<Novel>?> loadCachedFavorites() async => null;

  @override
  Future<List<Novel>> refreshFavorites() async {
    if (!online) {
      throw const SocketException('offline');
    }
    return [
      for (var id = 1; id <= 3; id++)
        Novel.fromCacheJson({
          'id': id,
          'title': '$id',
          'tags': id.isOdd ? '7,百合,$id,7' : '5,异世界,$id,5',
          'words': id,
        }),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SignedOutUsers implements UserRepository {
  @override
  Future<User?> getCurrentUser() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Adapter implements HttpClientAdapter {
  bool online = true;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (!online) {
      throw const SocketException('offline');
    }
    return ResponseBody.fromString(
      '{"code":1,"msg":"","novels":[],"pages":1,"page":"1","total":0}',
      200,
      headers: {
        'content-type': ['application/json'],
        'etag': ['"v1"'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FakeFavorites favorites;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
    favorites = _FakeFavorites();
    getIt
      ..registerSingleton<Logger>(Logger(level: Level.off))
      ..registerSingleton<FavoritesRepository>(favorites)
      ..registerSingleton<UserRepository>(_SignedOutUsers());
  });
  tearDown(getIt.reset);

  test('断网刷新返回失败并保留列表与筛选', () async {
    final bloc = FavoritesScreenBloc();
    addTearDown(bloc.close);
    List<int> shown() => (bloc.state as FavoritesScreenLoadedState)
        .arranged
        .map((novel) => novel.id)
        .toList();
    const filter = NovelFilter(tags: {'7'});
    expect(await bloc.refresh(), isTrue);
    expect(shown(), [1, 2, 3]);

    favorites.online = false;
    // 筛选只在本机进行，断网也能用。
    bloc.add(FavoritesScreenNovelFilterChanged(filter));
    expect(await bloc.refresh(), isFalse);
    expect(shown(), [1, 3]);
    // 提示没有网络，恢复后消失。
    Failure? stale() =>
        (bloc.state as FavoritesScreenLoadedState).staleFailure;
    expect(stale()?.type, isNotNull);

    favorites.online = true;
    expect(await bloc.refresh(), isTrue);
    expect(shown(), [1, 3]);
    expect(stale(), isNull);

    bloc.add(FavoritesScreenOrderChanged(sort: FavoritesSort.words));
    await bloc.stream.first;
    expect(shown(), [3, 1]);
    expect(
      (bloc.state as FavoritesScreenLoadedState).panelFilter,
      const NovelFilter(tags: {'7'}, order: 'words'),
    );
  });

  test('没有列表时断网刷新显示错误', () async {
    final bloc = FavoritesScreenBloc();
    addTearDown(bloc.close);
    favorites.online = false;
    expect(await bloc.refresh(), isFalse);
    final state = bloc.state;
    expect(state, isA<FavoritesScreenErrorState>());
    expect((state as FavoritesScreenErrorState).failure, isA<Failure>());
  });

  test('断网时收藏请求不会用 HTTP 缓存充当成功', () async {
    final adapter = _Adapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test/'))
      ..httpClientAdapter = adapter
      ..interceptors.add(
        DioCacheInterceptor(
          options: CacheOptions(
            store: MemCacheStore(),
            hitCacheOnErrorExcept: const [401, 403],
          ),
        ),
      );
    await dio.get<Object?>('plain');
    await MasiroApi.getPagedNovelCollection(page: 1, dio: dio);

    adapter.online = false;
    // 对照：普通请求断网时会拿到旧响应。
    expect((await dio.get<Object?>('plain')).data, isNotNull);
    await expectLater(
      MasiroApi.getPagedNovelCollection(page: 1, dio: dio),
      throwsA(isA<DioException>()),
    );
  });
}

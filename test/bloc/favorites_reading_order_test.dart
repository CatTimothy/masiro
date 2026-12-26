import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_bloc.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_event.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_state.dart';
import 'package:masiro/data/repository/favorites_repository.dart';
import 'package:masiro/data/repository/history_repository.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/model/user.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/constant.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFavorites implements FavoritesRepository {
  @override
  Future<List<Novel>?> loadCachedFavorites() async => [
        for (var id = 1; id <= 3; id++)
          Novel(
            id: id,
            title: '$id',
            brief: '',
            rank: 0,
            coverImg: '',
            author: null,
            lastUpdated: null,
            lastUpdatedTime: null,
            lvLimit: 0,
          ),
      ];

  @override
  Future<bool> revalidateFavorites() async => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SignedOutUsers implements UserRepository {
  @override
  Future<User?> getCurrentUser() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
    getIt
      ..registerSingleton<Logger>(Logger(level: Level.off))
      ..registerSingleton<FavoritesRepository>(_FakeFavorites())
      ..registerSingleton<UserRepository>(_SignedOutUsers());
  });
  tearDownAll(getIt.reset);

  test('写入阅读记录后收藏立即重新排序', () async {
    final history = HistoryRepository();
    Future<void> read(int novelId) => history.recordReading(
          userId: defaultUserId,
          novelId: novelId,
          chapterId: novelId,
          chapterTitle: '第一话',
          horizontal: true,
          page: 1,
          pageCount: 2,
          progress: 0.5,
          novelTitle: '$novelId',
          coverUrl: 'http://cover',
        );
    final bloc = FavoritesScreenBloc();
    Future<void> expectOrder(List<int> ids) => expectLater(
          bloc.stream,
          emitsThrough(
            predicate<FavoritesScreenState>(
              (state) =>
                  state is FavoritesScreenLoadedState &&
                  '${[for (final novel in state.arranged) novel.id]}' == '$ids',
            ),
          ),
        ).timeout(const Duration(seconds: 5));

    var expected = expectOrder([1, 2, 3]);
    bloc.add(FavoritesScreenRequested());
    await expected;

    // 只写记录，不向列表派发任何事件。
    expected = expectOrder([3, 1, 2]);
    await read(3);
    await expected;

    expected = expectOrder([2, 3, 1]);
    await read(2);
    await expected;

    await bloc.close();
  });
}

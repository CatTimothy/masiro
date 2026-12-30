import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_event.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_state.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/favorites_repository.dart';
import 'package:masiro/data/repository/history_repository.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/constant.dart';

typedef _FavoritesScreenBloc = Bloc<FavoritesScreenEvent, FavoritesScreenState>;

class FavoritesScreenBloc extends _FavoritesScreenBloc {
  final _favoritesRepository = getIt<FavoritesRepository>();
  final _preferences = PreferencesRepository();
  final _history = HistoryRepository();
  late final StreamSubscription<void> _readingSubscription;
  final Set<int> _removedNovelIds = <int>{};
  NovelFilter _novelFilter = NovelFilter.none;
  bool _revalidating = false;
  bool _revalidateQueued = false;

  FavoritesScreenBloc() : super(FavoritesScreenInitialState()) {
    on<FavoritesScreenRequested>(_onRequestFavoritesScreen);
    on<FavoritesScreenRefreshed>(_onRefreshFavoritesScreen);
    on<FavoritesScreenRevalidationRequested>(_onRevalidationRequested);
    on<FavoritesScreenSearched>(_onSearch);
    on<FavoritesScreenNovelRemoved>(_onNovelRemoved);
    on<FavoritesScreenOrderChanged>(_onOrderChanged);
    on<FavoritesScreenHistoryChanged>(_onHistoryChanged);
    on<FavoritesScreenNovelFilterChanged>(_onNovelFilterChanged);
    _readingSubscription = HistoryRepository.readingChanges.listen(
      (_) => add(FavoritesScreenHistoryChanged()),
    );
  }

  /// 重新拉取收藏；完成后返回是否成功。
  Future<bool> refresh() {
    final completer = Completer<bool>();
    add(FavoritesScreenRefreshed(completer: completer));
    return completer.future;
  }

  /// 记录联网更新的结果；[error] 为 null 表示成功。
  void _markUpdated(Emitter<FavoritesScreenState> emit, {Object? error}) {
    final current = state;
    if (current is FavoritesScreenLoadedState) {
      emit(
        error == null
            ? current.copyWith(clearStaleFailure: true)
            : current.copyWith(staleFailure: toFailure(error)),
      );
    }
  }

  void _onNovelFilterChanged(
    FavoritesScreenNovelFilterChanged event,
    Emitter<FavoritesScreenState> emit,
  ) {
    _novelFilter = event.filter;
    final current = state;
    if (current is FavoritesScreenLoadedState) {
      emit(current.copyWith(novelFilter: _novelFilter));
    }
  }

  @override
  Future<void> close() async {
    await _readingSubscription.cancel();
    return super.close();
  }

  Future<void> _onRequestFavoritesScreen(
    FavoritesScreenRequested event,
    Emitter<FavoritesScreenState> emit,
  ) async {
    _removedNovelIds.clear();
    _novelFilter = NovelFilter.none;
    try {
      final cached = await _favoritesRepository.loadCachedFavorites();
      if (cached != null) {
        emit(await _loaded(_filterRemoved(cached)));
        try {
          final changed = await _favoritesRepository.revalidateFavorites();
          if (!changed) {
            _markUpdated(emit);
            return;
          }
          final latest = await _favoritesRepository.loadCachedFavorites();
          if (latest != null) {
            emit(await _loaded(_filterRemoved(latest)));
          }
        } catch (e) {
          // 有缓存时后台校对失败不清空内容，只提示原因；下次进入会再试。
          _markUpdated(emit, error: e);
        }
        return;
      }
      final favorites = await _favoritesRepository.refreshFavorites();
      emit(await _loaded(_filterRemoved(favorites)));
    } catch (e) {
      emit(FavoritesScreenErrorState(failure: toFailure(e)));
    }
  }

  Future<void> _onRevalidationRequested(
    FavoritesScreenRevalidationRequested event,
    Emitter<FavoritesScreenState> emit,
  ) async {
    if (_revalidating) {
      _revalidateQueued = true;
      return;
    }
    if (state is! FavoritesScreenLoadedState) {
      return;
    }
    _revalidating = true;
    try {
      do {
        _revalidateQueued = false;
        final changed = await _favoritesRepository.revalidateFavorites();
        if (changed && state is FavoritesScreenLoadedState) {
          final latest = await _favoritesRepository.loadCachedFavorites();
          if (latest != null && state is FavoritesScreenLoadedState) {
            final filtered = _filterRemoved(latest);
            emit(await _loaded(filtered));
          }
        } else {
          _markUpdated(emit);
        }
      } while (_revalidateQueued);
    } catch (e) {
      // 后台核对失败保留当前列表，只提示原因。
      _markUpdated(emit, error: e);
    } finally {
      _revalidating = false;
    }
  }

  Future<void> _onRefreshFavoritesScreen(
    FavoritesScreenRefreshed event,
    Emitter<FavoritesScreenState> emit,
  ) async {
    try {
      final favorites = await _favoritesRepository.refreshFavorites();
      emit(await _loaded(_filterRemoved(favorites)));
      event.completer?.complete(true);
    } catch (e) {
      // 已有列表时保留原内容，由下拉头和提示条说明。
      if (state is FavoritesScreenLoadedState) {
        _markUpdated(emit, error: e);
      } else {
        emit(FavoritesScreenErrorState(failure: toFailure(e)));
      }
      event.completer?.complete(false);
    }
  }

  void _onNovelRemoved(
    FavoritesScreenNovelRemoved event,
    Emitter<FavoritesScreenState> emit,
  ) {
    _removedNovelIds.add(event.novelId);
    final current = state;
    if (current is! FavoritesScreenLoadedState) {
      return;
    }
    emit(
      current.copyWith(
        novels: _filterRemoved(current.novels),
      ),
    );
  }

  Future<void> _onSearch(
    FavoritesScreenSearched event,
    Emitter<FavoritesScreenState> emit,
  ) async {
    try {
      _novelFilter = event.filter;
      final favorites =
          await _favoritesRepository.searchFavorites(event.keyword);
      emit(await _loaded(_filterRemoved(favorites)));
    } catch (e) {
      emit(FavoritesScreenErrorState(failure: toFailure(e)));
    }
  }

  Future<void> _onOrderChanged(
    FavoritesScreenOrderChanged event,
    Emitter<FavoritesScreenState> emit,
  ) async {
    final current = state;
    if (current is FavoritesScreenLoadedState) {
      emit(
        current.copyWith(
          sort: event.sort,
          filter: event.filter,
          view: event.view,
        ),
      );
    }
    final sort = event.sort;
    if (sort != null) {
      await _preferences.setFavoritesSort(sort);
    }
    final filter = event.filter;
    if (filter != null) {
      await _preferences.setFavoritesFilter(filter);
    }
    final view = event.view;
    if (view != null) {
      await _preferences.setFavoritesView(view);
    }
  }

  /// 阅读记录变化后立即更新「最近阅读」顺序。
  Future<void> _onHistoryChanged(
    FavoritesScreenHistoryChanged event,
    Emitter<FavoritesScreenState> emit,
  ) async {
    final readAt = await _loadReadAt();
    final current = state;
    if (current is FavoritesScreenLoadedState) {
      emit(current.copyWith(readAt: readAt));
    }
  }

  Future<FavoritesScreenLoadedState> _loaded(List<Novel> novels) async {
    return FavoritesScreenLoadedState(
      novels: novels,
      readAt: await _loadReadAt(),
      sort: _preferences.favoritesSort,
      filter: _preferences.favoritesFilter,
      view: _preferences.favoritesView,
      novelFilter: _novelFilter,
    );
  }

  Future<Map<int, DateTime>> _loadReadAt() async {
    try {
      final user = await getIt<UserRepository>().getCurrentUser();
      final entries =
          await _history.loadReadingHistory(user?.userId ?? defaultUserId);
      return {for (final entry in entries) entry.novelId: entry.updatedAt};
    } catch (e) {
      // 读不到阅读记录只影响排序，列表照常显示。
      getIt<Logger>().w('favorites: load reading history failed: $e');
      return const {};
    }
  }

  List<Novel> _filterRemoved(List<Novel> novels) {
    if (_removedNovelIds.isEmpty) {
      return novels;
    }
    return novels
        .where((novel) => !_removedNovelIds.contains(novel.id))
        .toList();
  }
}

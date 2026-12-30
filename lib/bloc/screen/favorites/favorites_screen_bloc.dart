import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_event.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_state.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/favorites_repository.dart';
import 'package:masiro/data/repository/history_repository.dart';
import 'package:masiro/data/repository/model/novel.dart';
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
    _readingSubscription = HistoryRepository.readingChanges.listen(
      (_) => add(FavoritesScreenHistoryChanged()),
    );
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
    try {
      final cached = await _favoritesRepository.loadCachedFavorites();
      if (cached != null) {
        emit(await _loaded(_filterRemoved(cached)));
        try {
          final changed = await _favoritesRepository.revalidateFavorites();
          if (!changed) {
            return;
          }
          final latest = await _favoritesRepository.loadCachedFavorites();
          if (latest != null) {
            emit(await _loaded(_filterRemoved(latest)));
          }
        } catch (_) {
          // 有缓存时后台校对失败不清空内容；下次进入会再试。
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
        }
      } while (_revalidateQueued);
    } catch (_) {
      // 后台核对失败保留当前列表。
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
    } catch (e) {
      emit(FavoritesScreenErrorState(failure: toFailure(e)));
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

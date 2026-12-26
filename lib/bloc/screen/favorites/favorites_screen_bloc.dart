import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_event.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_state.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/favorites_repository.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/di/get_it.dart';

typedef _FavoritesScreenBloc = Bloc<FavoritesScreenEvent, FavoritesScreenState>;

class FavoritesScreenBloc extends _FavoritesScreenBloc {
  final _favoritesRepository = getIt<FavoritesRepository>();
  final Set<int> _removedNovelIds = <int>{};
  bool _revalidating = false;
  bool _revalidateQueued = false;

  FavoritesScreenBloc() : super(FavoritesScreenInitialState()) {
    on<FavoritesScreenRequested>(_onRequestFavoritesScreen);
    on<FavoritesScreenRefreshed>(_onRefreshFavoritesScreen);
    on<FavoritesScreenRevalidationRequested>(_onRevalidationRequested);
    on<FavoritesScreenSearched>(_onSearch);
    on<FavoritesScreenNovelRemoved>(_onNovelRemoved);
  }

  Future<void> _onRequestFavoritesScreen(
    FavoritesScreenRequested event,
    Emitter<FavoritesScreenState> emit,
  ) async {
    _removedNovelIds.clear();
    try {
      final cached = await _favoritesRepository.loadCachedFavorites();
      if (cached != null) {
        emit(FavoritesScreenLoadedState(novels: _filterRemoved(cached)));
        try {
          final changed = await _favoritesRepository.revalidateFavorites();
          if (!changed) {
            return;
          }
          final latest = await _favoritesRepository.loadCachedFavorites();
          if (latest != null) {
            emit(FavoritesScreenLoadedState(novels: _filterRemoved(latest)));
          }
        } catch (_) {
          // 有缓存时后台校对失败不清空内容；下次进入会再试。
        }
        return;
      }
      final favorites = await _favoritesRepository.refreshFavorites();
      emit(FavoritesScreenLoadedState(novels: _filterRemoved(favorites)));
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
            emit(FavoritesScreenLoadedState(novels: filtered));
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
      emit(FavoritesScreenLoadedState(novels: _filterRemoved(favorites)));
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
      emit(FavoritesScreenLoadedState(novels: _filterRemoved(favorites)));
    } catch (e) {
      emit(FavoritesScreenErrorState(failure: toFailure(e)));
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

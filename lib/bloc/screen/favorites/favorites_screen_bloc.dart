import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_event.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_state.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/favorites_repository.dart';
import 'package:masiro/di/get_it.dart';

typedef _FavoritesScreenBloc = Bloc<FavoritesScreenEvent, FavoritesScreenState>;

class FavoritesScreenBloc extends _FavoritesScreenBloc {
  final _favoritesRepository = getIt<FavoritesRepository>();

  FavoritesScreenBloc() : super(FavoritesScreenInitialState()) {
    on<FavoritesScreenRequested>(_onRequestFavoritesScreen);
    on<FavoritesScreenRefreshed>(_onRefreshFavoritesScreen);
    on<FavoritesScreenSearched>(_onSearch);
  }

  Future<void> _onRequestFavoritesScreen(
    FavoritesScreenRequested event,
    Emitter<FavoritesScreenState> emit,
  ) async {
    try {
      final favorites = await _favoritesRepository.getFavorites();
      emit(FavoritesScreenLoadedState(novels: favorites));
    } catch (e) {
      emit(FavoritesScreenErrorState(failure: toFailure(e)));
    }
  }

  Future<void> _onRefreshFavoritesScreen(
    FavoritesScreenRefreshed event,
    Emitter<FavoritesScreenState> emit,
  ) async {
    try {
      final favorites = await _favoritesRepository.refreshFavorites();
      emit(FavoritesScreenLoadedState(novels: favorites));
    } catch (e) {
      emit(FavoritesScreenErrorState(failure: toFailure(e)));
    }
  }

  Future<void> _onSearch(
    FavoritesScreenSearched event,
    Emitter<FavoritesScreenState> emit,
  ) async {
    try {
      final favorites =
          await _favoritesRepository.searchFavorites(event.keyword);
      emit(FavoritesScreenLoadedState(novels: favorites));
    } catch (e) {
      emit(FavoritesScreenErrorState(failure: toFailure(e)));
    }
  }
}

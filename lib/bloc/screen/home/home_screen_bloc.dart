import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/bloc/screen/home/home_screen_event.dart';
import 'package:masiro/bloc/screen/home/home_screen_state.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/network/response/recent_updates_response.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/di/get_it.dart';

class HomeScreenBloc extends Bloc<HomeScreenEvent, HomeScreenState> {
  final _repository = getIt<MasiroRepository>();

  HomeScreenBloc() : super(HomeScreenInitialState()) {
    on<HomeScreenRequested>(_onRequested);
    on<HomeScreenRefreshed>(_onRequested);
    on<HomeScreenTabChanged>(_onTabChanged);
  }

  void _onTabChanged(
    HomeScreenTabChanged event,
    Emitter<HomeScreenState> emit,
  ) {
    final current = state;
    if (current is HomeScreenLoadedState) {
      emit(current.copyWith(tabIndex: event.tabIndex));
    }
  }

  Future<void> _onRequested(
    HomeScreenEvent event,
    Emitter<HomeScreenState> emit,
  ) async {
    try {
      final response = await _repository.getRecentUpdates();
      final sections = await _repository.getHomeSections();
      List<RecentUpdateItem> random = const [];
      try {
        random = await _repository.getRandomNovels();
      } catch (_) {
        random = const [];
      }
      emit(
        HomeScreenLoadedState(
          groups: response.groups,
          sections: sections,
          randomItems: random,
        ),
      );
    } catch (e) {
      emit(HomeScreenErrorState(failure: toFailure(e)));
    }
  }
}

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/bloc/screen/home/home_screen_event.dart';
import 'package:masiro/bloc/screen/home/home_screen_state.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/di/get_it.dart';

class HomeScreenBloc extends Bloc<HomeScreenEvent, HomeScreenState> {
  final _repository = getIt<MasiroRepository>();

  HomeScreenBloc() : super(HomeScreenInitialState()) {
    on<HomeScreenRequested>(_onRequested);
    on<HomeScreenRefreshed>(_onRequested);
  }

  Future<void> _onRequested(
    HomeScreenEvent event,
    Emitter<HomeScreenState> emit,
  ) async {
    try {
      final items = await _repository.getRecentUpdates();
      emit(HomeScreenLoadedState(items: items));
    } catch (e) {
      emit(HomeScreenErrorState(failure: toFailure(e)));
    }
  }
}

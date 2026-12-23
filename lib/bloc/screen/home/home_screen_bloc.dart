import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/bloc/screen/home/home_screen_event.dart';
import 'package:masiro/bloc/screen/home/home_screen_state.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/network/home_sections_parser.dart';
import 'package:masiro/data/network/response/recent_updates_response.dart';
import 'package:masiro/data/repository/home_widget_service.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';

class HomeScreenBloc extends Bloc<HomeScreenEvent, HomeScreenState> {
  final _repository = getIt<MasiroRepository>();

  int _generation = 0;
  Completer<void>? _pendingRefresh;

  HomeScreenBloc() : super(HomeScreenInitialState()) {
    on<HomeScreenRequested>(_onRequested);
    on<HomeScreenRefreshed>(_onRequested);
    on<HomeScreenTabChanged>(_onTabChanged);
  }

  /// 发起一次首页刷新并等待真实加载完成。调用会取代仍在进行的旧请求，
  /// 旧请求的结果会被丢弃，所以即使首次加载卡住，刷新也始终生效。
  Future<void> refresh() {
    final completer = Completer<void>();
    add(HomeScreenRefreshed(completer: completer));
    return completer.future;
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
    final isRefresh = event is HomeScreenRefreshed;
    final completer = event is HomeScreenRefreshed ? event.completer : null;
    final generation = ++_generation;

    // 新请求开始时先结束上一次刷新的 Future，避免 EasyRefresh 等在一个
    // 已经被取代的请求上。新请求仍继续运行。
    final previous = _pendingRefresh;
    if (previous != null && !previous.isCompleted) {
      previous.complete();
    }
    _pendingRefresh = completer;

    try {
      // 三个首页数据源并行加载，可选数据源失败/超时只降级为空，不让首页
      // 无限转圈。最近更新是必需数据，失败则进入错误页。
      final recentFuture = _repository
          .getRecentUpdates(refresh: isRefresh)
          .timeout(const Duration(seconds: 15));
      final sectionsFuture = _loadSections(refresh: isRefresh);
      final randomFuture = _loadRandom();

      final response = await recentFuture;
      final sections = await sectionsFuture;
      final random = await randomFuture;
      final accountId =
          (await getIt<UserRepository>().getCurrentUser())?.userId;
      if (generation != _generation) {
        return;
      }
      emit(
        HomeScreenLoadedState(
          groups: response.groups,
          sections: sections,
          randomItems: random,
          fetchedAt: DateTime.now(),
          accountId: accountId,
        ),
      );
      HomeWidgetService.instance.scheduleUpdate();
    } catch (e) {
      if (generation != _generation) {
        return;
      }
      emit(HomeScreenErrorState(failure: toFailure(e)));
    } finally {
      if (generation == _generation &&
          completer != null &&
          !completer.isCompleted) {
        completer.complete();
      }
      if (identical(_pendingRefresh, completer)) {
        _pendingRefresh = null;
      }
    }
  }

  Future<HomeSections> _loadSections({required bool refresh}) async {
    try {
      return await _repository
          .getHomeSections(refresh: refresh)
          .timeout(const Duration(seconds: 12));
    } catch (_) {
      return HomeSections.empty;
    }
  }

  Future<List<RecentUpdateItem>> _loadRandom() async {
    try {
      return await _repository
          .getRandomNovels()
          .timeout(const Duration(seconds: 6));
    } catch (_) {
      return const <RecentUpdateItem>[];
    }
  }
}

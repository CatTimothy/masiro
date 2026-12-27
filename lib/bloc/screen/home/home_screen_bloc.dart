import 'dart:async';
import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/screen/home/home_screen_event.dart';
import 'package:masiro/bloc/screen/home/home_screen_state.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/network/home_sections_parser.dart';
import 'package:masiro/data/network/response/recent_updates_response.dart';
import 'package:masiro/data/repository/home_widget_service.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/announcement_link.dart';

class HomeScreenBloc extends Bloc<HomeScreenEvent, HomeScreenState> {
  final _repository = getIt<MasiroRepository>();

  int _generation = 0;
  Completer<void>? _pendingRefresh;

  /// 首页推荐只给标题和简介，封面/作者从详情页补；本次运行内复用。
  final Map<int, NovelDetailHeader> _recommendedNovels = {};

  HomeScreenBloc() : super(HomeScreenInitialState()) {
    on<HomeScreenRequested>(_onRequested);
    on<HomeScreenRefreshed>(_onRequested);
    on<HomeScreenTabChanged>(_onTabChanged);
  }

  /// 发起一次首页刷新并等待首屏（最近更新 + 板块快照/静态兜底）完成。
  /// 板块的 WebView 校验会在后台继续，结果到达后再更新页面。
  /// 新请求会取代仍在进行的旧请求，旧结果被丢弃。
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
    var loaded = false;
    var recommendedFuture = Future<void>.value();

    try {
      // 最近更新是必需数据；板块先展示本地快照/静态兜底，WebView 校验在
      // 后台完成后只更新 sections，不再让首页等 7~15 秒的 WebView。
      final recentFuture = _repository
          .getRecentUpdates(refresh: isRefresh)
          .timeout(const Duration(seconds: 15));
      final sectionsRefreshFuture = _refreshSections();
      final cache = await _repository.loadHomePageCache();
      final sectionsFuture = cache.sections.hasAny
          ? Future<HomeSections>.value(cache.sections)
          : _loadStaticSections();
      final randomFuture = _loadRandom(cache.randomItems);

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
          recommendedNovels: Map.of(_recommendedNovels),
          fetchedAt: DateTime.now(),
          accountId: accountId,
        ),
      );
      loaded = true;
      recommendedFuture = _loadRecommendedNovels(sections, generation, emit);
      // 下拉刷新/顶部刷新先结束，板块校验结果稍后再补。
      if (completer != null && !completer.isCompleted) {
        completer.complete();
      }
      HomeWidgetService.instance.scheduleUpdate();

      final refreshed = await sectionsRefreshFuture;
      if (generation != _generation || refreshed == null) {
        return;
      }
      final current = state;
      if (current is! HomeScreenLoadedState) {
        return;
      }
      if (_sectionsSignature(current.sections) ==
          _sectionsSignature(refreshed)) {
        return;
      }
      emit(current.copyWith(sections: refreshed));
      await recommendedFuture;
      recommendedFuture = _loadRecommendedNovels(refreshed, generation, emit);
    } catch (e) {
      if (loaded && generation == _generation) {
        _log('home background sections update failed: $e');
        return;
      }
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
      // 处理器结束后不能再 emit，等补全请求收尾。
      await recommendedFuture;
    }
  }

  /// 分批补全推荐作品的封面和作者；单个失败时卡片只显示标题和简介。
  Future<void> _loadRecommendedNovels(
    HomeSections sections,
    int generation,
    Emitter<HomeScreenState> emit,
  ) async {
    const batchSize = 3;
    final pending = <int>{
      for (final item in sections.recommendations)
        if (novelIdFromUrl(absoluteMasiroUrl(item.url)) case final int id
            when !_recommendedNovels.containsKey(id))
          id,
    }.toList();
    for (var i = 0; i < pending.length; i += batchSize) {
      if (generation != _generation) {
        return;
      }
      await Future.wait(
        pending.skip(i).take(batchSize).map((id) async {
          try {
            final detail = await _repository
                .getNovelDetail(id)
                .timeout(const Duration(seconds: 15));
            _recommendedNovels[id] = detail.header;
          } catch (error) {
            _log('home recommended novel $id failed: $error');
          }
        }),
      );
      final current = state;
      if (generation != _generation || current is! HomeScreenLoadedState) {
        return;
      }
      emit(current.copyWith(recommendedNovels: Map.of(_recommendedNovels)));
    }
  }

  Future<HomeSections> _loadStaticSections() async {
    try {
      return await _repository
          .loadStaticHomeSections()
          .timeout(const Duration(seconds: 8));
    } catch (error) {
      _log('home static sections failed: $error');
      return HomeSections.empty;
    }
  }

  Future<HomeSections?> _refreshSections() async {
    try {
      return await _repository.refreshHomeSections();
    } catch (error) {
      _log('home sections refresh failed: $error');
      return null;
    }
  }

  Future<List<RecentUpdateItem>> _loadRandom(
    List<RecentUpdateItem> cached,
  ) async {
    try {
      return await _repository
          .getRandomNovels()
          .timeout(const Duration(seconds: 6));
    } catch (error) {
      _log('home random failed: $error');
      return cached;
    }
  }

  void _log(String message) {
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().w(message);
    }
  }
}

String _sectionsSignature(HomeSections sections) =>
    jsonEncode(sections.toJson());

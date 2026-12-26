import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/screen/search/search_screen_event.dart';
import 'package:masiro/bloc/screen/search/search_screen_state.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/di/get_it.dart';

class SearchScreenBloc extends Bloc<SearchScreenEvent, SearchScreenState> {
  final masiroRepository = getIt<MasiroRepository>();

  SearchScreenBloc() : super(const SearchScreenLoadedState()) {
    on<SearchScreenSearched>(_onSearchScreenSearched);
    on<SearchScreenTagSearched>(_onSearchScreenTagSearched);
    on<SearchScreenBottomReached>(_onSearchScreenBottomReached);
  }

  Future<void> _onSearchScreenTagSearched(
    SearchScreenTagSearched event,
    Emitter<SearchScreenState> emit,
  ) async {
    emit(SearchScreenLoadingState(keyword: event.tagName));
    String? tagId;
    try {
      tagId = await masiroRepository.findTagIdByName(event.tagName);
    } catch (e) {
      // 拿不到筛选项（网络等）就退回关键字搜索，不阻断。
      getIt<Logger>().w('search: tag lookup failed, fallback to keyword: $e');
      tagId = null;
    }
    final searched = tagId == null
        ? SearchScreenSearched(keyword: event.tagName)
        : SearchScreenSearched(
            keyword: '',
            filter: NovelFilter(tags: {tagId}),
          );
    await _onSearchScreenSearched(searched, emit);
  }

  Future<void> _onSearchScreenSearched(
    SearchScreenSearched event,
    Emitter<SearchScreenState> emit,
  ) async {
    try {
      emit(
        SearchScreenLoadingState(
          keyword: event.keyword,
          filter: event.filter,
        ),
      );
      final keyword = event.keyword;
      final filter = event.filter;
      final result = await masiroRepository.searchNovels(
        keyword: keyword,
        page: 1,
        isOriginal: filter.original,
        status: filter.status,
        order: filter.order,
        tags: filter.tags.isEmpty ? null : filter.tags.join(','),
      );
      emit(
        SearchScreenLoadedState(
          keyword: keyword,
          filter: filter,
          novels: result.data,
          page: 1,
          totalCount: result.totalCount,
          totalPages: result.totalPages,
          infiniteListStatus: InfiniteListStatus.success,
        ),
      );
    } catch (e) {
      emit(
        SearchScreenErrorState(
          failure: toFailure(e),
          keyword: event.keyword,
          filter: event.filter,
        ),
      );
      return;
    }
    await _loadFilterOptions(event.filter, emit);
  }

  /// 搜索结果先出来，再补筛选项名称；失败只是不显示名称。
  Future<void> _loadFilterOptions(
    NovelFilter filter,
    Emitter<SearchScreenState> emit,
  ) async {
    if (filter.status == null && filter.order == null && filter.tags.isEmpty) {
      return;
    }
    try {
      final options = await masiroRepository.getFilterOptions();
      final current = state;
      if (current is SearchScreenLoadedState) {
        emit(current.copyWith(filterOptions: options));
      }
    } catch (e) {
      getIt<Logger>().w('search: load filter options failed: $e');
    }
  }

  /// 翻页期间筛选项可能刚好到达，沿用最新的一份。
  NovelFilterOptions? get _currentFilterOptions {
    final current = state;
    return current is SearchScreenLoadedState ? current.filterOptions : null;
  }

  Future<void> _onSearchScreenBottomReached(
    SearchScreenBottomReached event,
    Emitter<SearchScreenState> emit,
  ) async {
    final completer = event.completer;
    if (state is! SearchScreenLoadedState) {
      completer?.complete(SearchLoadMoreResult.failed);
      return;
    }
    final loadedState = state as SearchScreenLoadedState;
    if (loadedState.infiniteListStatus == InfiniteListStatus.loading) {
      completer?.complete(SearchLoadMoreResult.success);
      return;
    }
    if (loadedState.page >= loadedState.totalPages) {
      completer?.complete(SearchLoadMoreResult.noMore);
      return;
    }
    try {
      emit(
        loadedState.copyWith(infiniteListStatus: InfiniteListStatus.loading),
      );
      final nextPage = loadedState.page + 1;
      final filter = loadedState.filter;
      final result = await masiroRepository.searchNovels(
        keyword: loadedState.keyword,
        page: nextPage,
        isOriginal: filter.original,
        status: filter.status,
        order: filter.order,
        tags: filter.tags.isEmpty ? null : filter.tags.join(','),
      );
      final novels = loadedState.novels..addAll(result.data);
      emit(
        loadedState.copyWith(
          filterOptions: _currentFilterOptions,
          novels: novels,
          page: nextPage,
          infiniteListStatus: InfiniteListStatus.success,
        ),
      );
      completer?.complete(
        nextPage >= loadedState.totalPages
            ? SearchLoadMoreResult.noMore
            : SearchLoadMoreResult.success,
      );
    } catch (e) {
      emit(
        loadedState.copyWith(
          filterOptions: _currentFilterOptions,
          infiniteListStatus: InfiniteListStatus.failure,
        ),
      );
      completer?.complete(SearchLoadMoreResult.failed);
    }
  }
}

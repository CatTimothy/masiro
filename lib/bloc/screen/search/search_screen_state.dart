import 'package:equatable/equatable.dart';
import 'package:masiro/data/repository/model/failure.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';

sealed class SearchScreenState extends Equatable {
  const SearchScreenState({this.keyword = '', this.filter = NovelFilter.none});

  final String keyword;

  /// 当前筛选条件（翻页、修改条件时沿用）。
  final NovelFilter filter;

  @override
  List<Object?> get props => [keyword, filter];
}

class SearchScreenLoadingState extends SearchScreenState {
  const SearchScreenLoadingState({super.keyword, super.filter});
}

class SearchScreenErrorState extends SearchScreenState {
  final Failure? failure;

  const SearchScreenErrorState({this.failure, super.keyword, super.filter});

  @override
  List<Object?> get props => [failure, keyword, filter];
}

class SearchScreenLoadedState extends SearchScreenState {
  /// 站点筛选项，用来把 [filter] 里的取值显示成名称。
  final NovelFilterOptions filterOptions;

  /// Stores the search results of novels
  final List<Novel> novels;

  /// Stores the current page number
  final int page;

  final int totalCount;

  final int totalPages;

  /// Indicates the loading status of the infinitely scrollable list of novels
  final InfiniteListStatus infiniteListStatus;

  const SearchScreenLoadedState({
    super.keyword,
    super.filter,
    this.filterOptions = NovelFilterOptions.empty,
    this.novels = const [],
    this.page = 1,
    this.totalCount = 0,
    this.totalPages = 0,
    this.infiniteListStatus = InfiniteListStatus.success,
  });

  SearchScreenLoadedState copyWith({
    String? keyword,
    NovelFilter? filter,
    NovelFilterOptions? filterOptions,
    List<Novel>? novels,
    int? page,
    int? totalCount,
    int? totalPages,
    InfiniteListStatus? infiniteListStatus,
  }) {
    return SearchScreenLoadedState(
      keyword: keyword ?? this.keyword,
      filter: filter ?? this.filter,
      filterOptions: filterOptions ?? this.filterOptions,
      novels: novels ?? this.novels,
      page: page ?? this.page,
      totalCount: totalCount ?? this.totalCount,
      totalPages: totalPages ?? this.totalPages,
      infiniteListStatus: infiniteListStatus ?? this.infiniteListStatus,
    );
  }

  @override
  List<Object?> get props => [
        keyword,
        filter,
        filterOptions,
        novels,
        page,
        totalCount,
        totalPages,
        infiniteListStatus,
      ];
}

enum InfiniteListStatus { loading, success, failure }

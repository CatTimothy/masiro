import 'package:equatable/equatable.dart';
import 'package:masiro/data/repository/model/failure.dart';
import 'package:masiro/data/repository/model/novel.dart';

sealed class SearchScreenState extends Equatable {
  @override
  List<Object?> get props => [];
}

class SearchScreenLoadingState extends SearchScreenState {}

class SearchScreenErrorState extends SearchScreenState {
  final Failure? failure;

  SearchScreenErrorState({this.failure});

  @override
  List<Object?> get props => [failure];
}

class SearchScreenLoadedState extends SearchScreenState {
  final String keyword;

  /// 当前筛选：null = 不限，true = 原作，false = 译作。
  final bool? isOriginal;

  /// Stores the search results of novels
  final List<Novel> novels;

  /// Stores the current page number
  final int page;

  final int totalCount;

  final int totalPages;

  /// Indicates the loading status of the infinitely scrollable list of novels
  final InfiniteListStatus infiniteListStatus;

  SearchScreenLoadedState({
    this.keyword = '',
    this.isOriginal,
    this.novels = const [],
    this.page = 1,
    this.totalCount = 0,
    this.totalPages = 0,
    this.infiniteListStatus = InfiniteListStatus.success,
  });

  SearchScreenLoadedState copyWith({
    String? keyword,
    bool? isOriginal,
    List<Novel>? novels,
    int? page,
    int? totalCount,
    int? totalPages,
    InfiniteListStatus? infiniteListStatus,
  }) {
    return SearchScreenLoadedState(
      keyword: keyword ?? this.keyword,
      isOriginal: isOriginal ?? this.isOriginal,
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
        isOriginal,
        novels,
        page,
        totalCount,
        totalPages,
        infiniteListStatus,
      ];
}

enum InfiniteListStatus { loading, success, failure }

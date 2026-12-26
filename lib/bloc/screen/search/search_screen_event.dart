import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';

sealed class SearchScreenEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

final class SearchScreenSearched extends SearchScreenEvent {
  final String keyword;

  /// 当前筛选条件。
  final NovelFilter filter;

  SearchScreenSearched({required this.keyword, this.filter = NovelFilter.none});

  @override
  List<Object?> get props => [keyword, filter];
}

enum SearchLoadMoreResult { success, noMore, failed }

final class SearchScreenBottomReached extends SearchScreenEvent {
  SearchScreenBottomReached({this.completer});

  final Completer<SearchLoadMoreResult>? completer;
}

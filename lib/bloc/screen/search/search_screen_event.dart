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

/// 从作品详情点标签进来：按标签筛选；站点没有这个标签时退回关键字搜索。
final class SearchScreenTagSearched extends SearchScreenEvent {
  final String tagName;

  SearchScreenTagSearched({required this.tagName});

  @override
  List<Object?> get props => [tagName];
}

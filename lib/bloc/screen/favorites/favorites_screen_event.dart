import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:masiro/data/repository/model/favorites_order.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';

sealed class FavoritesScreenEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

final class FavoritesScreenRequested extends FavoritesScreenEvent {}

final class FavoritesScreenRefreshed extends FavoritesScreenEvent {
  FavoritesScreenRefreshed({this.completer});

  /// 刷新结束时给出是否成功。
  final Completer<bool>? completer;

  @override
  List<Object?> get props => [completer];
}

/// 修改筛选面板的条件；只在本次打开期间有效。
final class FavoritesScreenNovelFilterChanged extends FavoritesScreenEvent {
  FavoritesScreenNovelFilterChanged(this.filter);

  final NovelFilter filter;

  @override
  List<Object?> get props => [filter];
}

final class FavoritesScreenRevalidationRequested
    extends FavoritesScreenEvent {}

final class FavoritesScreenSearched extends FavoritesScreenEvent {
  FavoritesScreenSearched({
    this.keyword = '',
    this.filter = NovelFilter.none,
  });

  final String keyword;
  final NovelFilter filter;

  @override
  List<Object?> get props => [keyword, filter];
}

final class FavoritesScreenNovelRemoved extends FavoritesScreenEvent {
  FavoritesScreenNovelRemoved(this.novelId);

  final int novelId;

  @override
  List<Object?> get props => [novelId];
}

/// 修改排序、筛选或显示方式；未传的一项保持不变。
final class FavoritesScreenOrderChanged extends FavoritesScreenEvent {
  FavoritesScreenOrderChanged({this.sort, this.filter, this.view});

  final FavoritesSort? sort;
  final FavoritesFilter? filter;
  final FavoritesView? view;

  @override
  List<Object?> get props => [sort, filter, view];
}

final class FavoritesScreenHistoryChanged extends FavoritesScreenEvent {}

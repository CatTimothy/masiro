import 'package:equatable/equatable.dart';
import 'package:masiro/data/repository/model/favorites_order.dart';

sealed class FavoritesScreenEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

final class FavoritesScreenRequested extends FavoritesScreenEvent {}

final class FavoritesScreenRefreshed extends FavoritesScreenEvent {}

final class FavoritesScreenRevalidationRequested
    extends FavoritesScreenEvent {}

final class FavoritesScreenSearched extends FavoritesScreenEvent {
  FavoritesScreenSearched({this.keyword = ''});

  final String keyword;

  @override
  List<Object?> get props => [keyword];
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

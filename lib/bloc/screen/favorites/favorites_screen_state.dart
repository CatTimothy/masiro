import 'package:equatable/equatable.dart';
import 'package:masiro/data/repository/model/failure.dart';
import 'package:masiro/data/repository/model/favorites_order.dart';
import 'package:masiro/data/repository/model/novel.dart';

sealed class FavoritesScreenState extends Equatable {
  @override
  List<Object?> get props => [];
}

class FavoritesScreenInitialState extends FavoritesScreenState {}

class FavoritesScreenErrorState extends FavoritesScreenState {
  final Failure? failure;

  FavoritesScreenErrorState({this.failure});

  @override
  List<Object?> get props => [failure];
}

class FavoritesScreenLoadedState extends FavoritesScreenState {
  /// 全部收藏（站点顺序）。
  final List<Novel> novels;

  /// 作品 id → 最近阅读时间。
  final Map<int, DateTime> readAt;
  final FavoritesSort sort;
  final FavoritesFilter filter;
  final FavoritesView view;

  FavoritesScreenLoadedState({
    this.novels = const [],
    this.readAt = const {},
    this.sort = FavoritesSort.recentRead,
    this.filter = FavoritesFilter.all,
    this.view = FavoritesView.card,
  });

  /// 排序、筛选后的收藏。
  late final List<Novel> arranged = arrangeFavorites(
    novels,
    readAt: readAt,
    sort: sort,
    filter: filter,
  );

  FavoritesScreenLoadedState copyWith({
    List<Novel>? novels,
    Map<int, DateTime>? readAt,
    FavoritesSort? sort,
    FavoritesFilter? filter,
    FavoritesView? view,
  }) {
    return FavoritesScreenLoadedState(
      novels: novels ?? this.novels,
      readAt: readAt ?? this.readAt,
      sort: sort ?? this.sort,
      filter: filter ?? this.filter,
      view: view ?? this.view,
    );
  }

  @override
  List<Object?> get props => [novels, readAt, sort, filter, view];
}

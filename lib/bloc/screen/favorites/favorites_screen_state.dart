import 'package:equatable/equatable.dart';
import 'package:masiro/data/repository/model/failure.dart';
import 'package:masiro/data/repository/model/favorites_order.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';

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

  /// 类型、状态与标签条件，在本机过滤；排序和已读见 [sort]、[filter]。
  final NovelFilter novelFilter;

  /// 最近一次联网更新失败的原因；非空表示列表是之前保存的内容。
  final Failure? staleFailure;

  /// 排序、已读与其它条件合在一起，对应筛选面板。
  NovelFilter get panelFilter => NovelFilter(
        status: novelFilter.status,
        original: novelFilter.original,
        tags: novelFilter.tags,
        order: sort.name,
        read: filter.asRead,
      );

  FavoritesScreenLoadedState({
    this.novels = const [],
    this.readAt = const {},
    this.sort = FavoritesSort.recentRead,
    this.filter = FavoritesFilter.all,
    this.view = FavoritesView.card,
    this.novelFilter = NovelFilter.none,
    this.staleFailure,
  });

  /// 符合 [novelFilter] 的收藏。
  late final List<Novel> matching = filterFavorites(novels, novelFilter);

  /// 排序、筛选后的收藏。
  late final List<Novel> arranged = arrangeFavorites(
    matching,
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
    NovelFilter? novelFilter,
    Failure? staleFailure,
    bool clearStaleFailure = false,
  }) {
    return FavoritesScreenLoadedState(
      novels: novels ?? this.novels,
      readAt: readAt ?? this.readAt,
      sort: sort ?? this.sort,
      filter: filter ?? this.filter,
      view: view ?? this.view,
      novelFilter: novelFilter ?? this.novelFilter,
      staleFailure:
          clearStaleFailure ? null : (staleFailure ?? this.staleFailure),
    );
  }

  @override
  List<Object?> get props => [
        novels,
        readAt,
        sort,
        filter,
        view,
        novelFilter,
        staleFailure,
      ];
}

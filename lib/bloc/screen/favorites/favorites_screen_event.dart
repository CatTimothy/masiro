import 'package:equatable/equatable.dart';

sealed class FavoritesScreenEvent extends Equatable {
  @override
  List<Object> get props => [];
}

final class FavoritesScreenRequested extends FavoritesScreenEvent {}

final class FavoritesScreenRefreshed extends FavoritesScreenEvent {}

final class FavoritesScreenRevalidationRequested
    extends FavoritesScreenEvent {}

final class FavoritesScreenSearched extends FavoritesScreenEvent {
  FavoritesScreenSearched({this.keyword = ''});

  final String keyword;

  @override
  List<Object> get props => [keyword];
}

final class FavoritesScreenNovelRemoved extends FavoritesScreenEvent {
  FavoritesScreenNovelRemoved(this.novelId);

  final int novelId;

  @override
  List<Object> get props => [novelId];
}

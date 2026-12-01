import 'package:equatable/equatable.dart';
import 'package:masiro/data/repository/model/failure.dart';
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
  final List<Novel> novels;

  FavoritesScreenLoadedState({this.novels = const []});

  FavoritesScreenLoadedState copyWith({List<Novel>? novels}) {
    return FavoritesScreenLoadedState(novels: novels ?? this.novels);
  }

  @override
  List<Object?> get props => [novels];
}

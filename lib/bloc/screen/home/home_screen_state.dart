import 'package:equatable/equatable.dart';
import 'package:masiro/data/network/response/recent_updates_response.dart';
import 'package:masiro/data/repository/model/failure.dart';

sealed class HomeScreenState extends Equatable {
  @override
  List<Object?> get props => [];
}

class HomeScreenInitialState extends HomeScreenState {}

class HomeScreenLoadedState extends HomeScreenState {
  HomeScreenLoadedState({this.items = const []});

  final List<RecentUpdateItem> items;

  @override
  List<Object?> get props => [items];
}

class HomeScreenErrorState extends HomeScreenState {
  HomeScreenErrorState({this.failure});

  final Failure? failure;

  @override
  List<Object?> get props => [failure];
}

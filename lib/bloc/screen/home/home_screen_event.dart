import 'package:equatable/equatable.dart';

sealed class HomeScreenEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

final class HomeScreenRequested extends HomeScreenEvent {}

final class HomeScreenRefreshed extends HomeScreenEvent {}

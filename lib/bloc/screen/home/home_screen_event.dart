import 'package:equatable/equatable.dart';

sealed class HomeScreenEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

final class HomeScreenRequested extends HomeScreenEvent {}

final class HomeScreenRefreshed extends HomeScreenEvent {}

final class HomeScreenTabChanged extends HomeScreenEvent {
  HomeScreenTabChanged({required this.tabIndex});

  final int tabIndex;

  @override
  List<Object?> get props => [tabIndex];
}

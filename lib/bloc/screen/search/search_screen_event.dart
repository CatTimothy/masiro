import 'package:equatable/equatable.dart';

sealed class SearchScreenEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

final class SearchScreenSearched extends SearchScreenEvent {
  final String keyword;

  /// null = 不限；true = 只看原作；false = 只看译作。
  final bool? isOriginal;

  SearchScreenSearched({required this.keyword, this.isOriginal});

  @override
  List<Object?> get props => [keyword, isOriginal];
}

final class SearchScreenBottomReached extends SearchScreenEvent {}

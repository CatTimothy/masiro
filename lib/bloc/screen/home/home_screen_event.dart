import 'dart:async';

import 'package:equatable/equatable.dart';

sealed class HomeScreenEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

final class HomeScreenRequested extends HomeScreenEvent {}

/// 首页刷新。[completer] 让 EasyRefresh 能等待这次网络请求真正完成。
final class HomeScreenRefreshed extends HomeScreenEvent {
  HomeScreenRefreshed({this.completer});

  final Completer<void>? completer;
}

final class HomeScreenTabChanged extends HomeScreenEvent {
  HomeScreenTabChanged({required this.tabIndex});

  final int tabIndex;

  @override
  List<Object?> get props => [tabIndex];
}

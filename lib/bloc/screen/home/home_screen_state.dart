import 'package:equatable/equatable.dart';
import 'package:masiro/data/network/home_sections_parser.dart';
import 'package:masiro/data/network/response/recent_updates_response.dart';
import 'package:masiro/data/repository/model/failure.dart';

sealed class HomeScreenState extends Equatable {
  @override
  List<Object?> get props => [];
}

class HomeScreenInitialState extends HomeScreenState {}

class HomeScreenLoadedState extends HomeScreenState {
  HomeScreenLoadedState({
    this.groups = const [],
    this.tabIndex = 0,
    this.sections = HomeSections.empty,
    this.randomItems = const [],
    this.fetchedAt,
    this.accountId,
  });

  /// 两组最近更新：0 = 翻译，1 = 原创。
  final List<List<RecentUpdateItem>> groups;

  /// 当前选中的分组。
  final int tabIndex;

  /// 公告 / 小说推荐 / 论坛推荐。
  final HomeSections sections;

  /// 随机推荐。
  final List<RecentUpdateItem> randomItems;

  /// 最近一次首页网络数据完成的时间，用于刷新频率判断。
  final DateTime? fetchedAt;

  /// 这份首页数据所属的账号。
  final int? accountId;

  List<RecentUpdateItem> get items =>
      groups.isEmpty ? const [] : groups[tabIndex.clamp(0, groups.length - 1)];

  HomeScreenLoadedState copyWith({
    int? tabIndex,
    HomeSections? sections,
  }) =>
      HomeScreenLoadedState(
        groups: groups,
        tabIndex: tabIndex ?? this.tabIndex,
        sections: sections ?? this.sections,
        randomItems: randomItems,
        fetchedAt: fetchedAt,
        accountId: accountId,
      );

  @override
  List<Object?> get props => [
        groups,
        tabIndex,
        sections,
        randomItems,
        fetchedAt,
        accountId,
      ];
}

class HomeScreenErrorState extends HomeScreenState {
  HomeScreenErrorState({this.failure});

  final Failure? failure;

  @override
  List<Object?> get props => [failure];
}

import 'package:equatable/equatable.dart';
import 'package:masiro/data/repository/model/failure.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';

sealed class NovelScreenState extends Equatable {
  @override
  List<Object?> get props => [];
}

class NovelScreenInitialState extends NovelScreenState {}

class NovelScreenErrorState extends NovelScreenState {
  final Failure? failure;

  NovelScreenErrorState({this.failure});

  @override
  List<Object?> get props => [failure];
}

class NovelScreenLoadedState extends NovelScreenState {
  final NovelDetail novelDetail;

  /// 当前显示的是本机缓存时，它的保存时间；离线目录拼出来的没有时间。
  final DateTime? savedAt;

  /// 最近一次刷新失败的原因；内容仍是之前的。
  final Failure? refreshFailure;

  /// 上次读到的那一章已读的比例（0~1）；本机没有记录时为 `null`。
  final double? chapterProgress;

  NovelScreenLoadedState({
    required this.novelDetail,
    this.savedAt,
    this.refreshFailure,
    this.chapterProgress,
  });

  NovelScreenLoadedState copyWith({
    NovelDetail? novelDetail,
    Failure? refreshFailure,
  }) {
    return NovelScreenLoadedState(
      novelDetail: novelDetail ?? this.novelDetail,
      savedAt: savedAt,
      refreshFailure: refreshFailure ?? this.refreshFailure,
      chapterProgress: chapterProgress,
    );
  }

  @override
  List<Object?> get props => [
        novelDetail,
        savedAt,
        refreshFailure,
        chapterProgress,
      ];
}

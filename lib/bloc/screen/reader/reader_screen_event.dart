import 'package:equatable/equatable.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';

sealed class ReaderScreenEvent extends Equatable {
  @override
  List<Object> get props => [];
}

final class ReaderScreenChapterDetailRequested extends ReaderScreenEvent {
  final int chapterId;

  ReaderScreenChapterDetailRequested({required this.chapterId});

  @override
  List<Object> get props => [chapterId];
}

final class ReaderScreenHudToggled extends ReaderScreenEvent {}

final class ReaderScreenPositionChanged extends ReaderScreenEvent {
  final ReadPosition position;

  ReaderScreenPositionChanged({required this.position});

  @override
  List<Object> get props => [position];
}

final class ReaderScreenChapterNavigated extends ReaderScreenEvent {
  final int chapterId;

  /// 进入新章节时从开头读（常规的「下一章」）。
  final bool startAtBeginning;

  /// 进入新章节时直接到末尾（往前翻章时用）。
  final bool startAtEnd;

  ReaderScreenChapterNavigated({
    required this.chapterId,
    this.startAtBeginning = false,
    this.startAtEnd = false,
  });

  @override
  List<Object> get props => [chapterId, startAtBeginning, startAtEnd];
}

final class ReaderScreenFontSizeChanged extends ReaderScreenEvent {
  final int fontSize;

  ReaderScreenFontSizeChanged({required this.fontSize});

  @override
  List<Object> get props => [fontSize];
}

/// 阅读设置（方向、间距、翻页动画、开关等）整体更新。
final class ReaderScreenSettingsChanged extends ReaderScreenEvent {
  final ReaderSettings settings;

  ReaderScreenSettingsChanged({required this.settings});

  @override
  List<Object> get props => [settings];
}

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

final class ReaderScreenDirectionChanged extends ReaderScreenEvent {
  final ReaderDirection direction;
  final bool perNovel;

  ReaderScreenDirectionChanged({
    required this.direction,
    required this.perNovel,
  });

  @override
  List<Object> get props => [direction, perNovel];
}

final class ReaderScreenAutoNextChapterChanged extends ReaderScreenEvent {
  final bool enabled;

  ReaderScreenAutoNextChapterChanged({required this.enabled});

  @override
  List<Object> get props => [enabled];
}

final class ReaderScreenMarginsChanged extends ReaderScreenEvent {
  final double horizontal;
  final double vertical;

  ReaderScreenMarginsChanged({
    required this.horizontal,
    required this.vertical,
  });

  @override
  List<Object> get props => [horizontal, vertical];
}

final class ReaderScreenVolumeKeysChanged extends ReaderScreenEvent {
  final bool enabled;

  ReaderScreenVolumeKeysChanged({required this.enabled});

  @override
  List<Object> get props => [enabled];
}

final class ReaderScreenShowOriginalBlankChanged extends ReaderScreenEvent {
  final bool enabled;

  ReaderScreenShowOriginalBlankChanged({required this.enabled});

  @override
  List<Object> get props => [enabled];
}

final class ReaderScreenPageTurnChanged extends ReaderScreenEvent {
  final ReaderPageTurn pageTurn;

  ReaderScreenPageTurnChanged({required this.pageTurn});

  @override
  List<Object> get props => [pageTurn];
}

final class ReaderScreenFirstLineIndentChanged extends ReaderScreenEvent {
  final bool enabled;

  ReaderScreenFirstLineIndentChanged({required this.enabled});

  @override
  List<Object> get props => [enabled];
}

final class ReaderScreenChapterActionsChanged extends ReaderScreenEvent {
  final bool enabled;

  ReaderScreenChapterActionsChanged({required this.enabled});

  @override
  List<Object> get props => [enabled];
}

final class ReaderScreenTextSelectionChanged extends ReaderScreenEvent {
  final bool enabled;

  ReaderScreenTextSelectionChanged({required this.enabled});

  @override
  List<Object> get props => [enabled];
}

import 'package:equatable/equatable.dart';

/// 阅读方向：上下滚动，或左右翻页（从左往右 / 从右往左）。
enum ReaderDirection {
  vertical,
  horizontalLtr,
  horizontalRtl;

  bool get isHorizontal => this != ReaderDirection.vertical;

  /// PageView 需要 `reverse`：从右往左阅读时反向排布。
  bool get isRightToLeft => this == ReaderDirection.horizontalRtl;

  static ReaderDirection fromName(String? name) {
    return ReaderDirection.values.firstWhere(
      (direction) => direction.name == name,
      orElse: () => ReaderDirection.vertical,
    );
  }
}

/// 阅读设置：方向作用范围（全局 / 仅当前作品）+ 是否连续翻章。
class ReaderSettings extends Equatable {
  final ReaderDirection direction;

  /// true 表示 [direction] 只对当前作品生效。
  final bool perNovel;

  final bool autoNextChapter;

  const ReaderSettings({
    this.direction = ReaderDirection.vertical,
    this.perNovel = false,
    this.autoNextChapter = true,
  });

  ReaderSettings copyWith({
    ReaderDirection? direction,
    bool? perNovel,
    bool? autoNextChapter,
  }) {
    return ReaderSettings(
      direction: direction ?? this.direction,
      perNovel: perNovel ?? this.perNovel,
      autoNextChapter: autoNextChapter ?? this.autoNextChapter,
    );
  }

  @override
  List<Object?> get props => [direction, perNovel, autoNextChapter];
}

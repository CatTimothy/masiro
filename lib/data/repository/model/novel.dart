import 'package:equatable/equatable.dart';

final class Novel extends Equatable {
  final int id;
  final String title;
  final String brief;
  final int rank;
  final String coverImg;
  final String? author;
  final String? lastUpdated;
  final String? lastUpdatedTime;
  final int lvLimit;

  /// 站点标签原文。
  final String tags;

  /// 是否 R17（站点标记），用于设置里的「屏蔽 R17 作品」。
  final bool r17;

  const Novel({
    required this.id,
    required this.title,
    required this.brief,
    required this.rank,
    required this.coverImg,
    required this.author,
    required this.lastUpdated,
    required this.lastUpdatedTime,
    required this.lvLimit,
    this.tags = '',
    this.r17 = false,
  });

  @override
  List<Object?> get props => [
        id,
        title,
        brief,
        rank,
        coverImg,
        author,
        lastUpdated,
        lastUpdatedTime,
        lvLimit,
        tags,
        r17,
      ];
}

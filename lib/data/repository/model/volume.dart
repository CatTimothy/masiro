import 'package:equatable/equatable.dart';

class Volume extends Equatable {
  final int id;
  final String title;
  final List<Chapter> chapters;

  const Volume({
    required this.id,
    required this.title,
    required this.chapters,
  });

  /// 本机缓存与离线下载共用的格式。
  Map<String, dynamic> toCacheJson() => {
        'id': id,
        'title': title,
        'chapters': [
          for (final chapter in chapters)
            {
              'id': chapter.id,
              'novelId': chapter.novelId,
              'volumeId': chapter.volumeId,
              'title': chapter.title,
              'limitLv': chapter.limitLv,
              'cost': chapter.cost,
              'createdTime': chapter.createdTime.toIso8601String(),
              'updatedTime': chapter.updatedTime.toIso8601String(),
            },
        ],
      };

  /// 缺少 id 时返回 `null`。
  static Volume? fromCacheJson(Map<String, dynamic> json) {
    final chapters = <Chapter>[];
    final rawChapters = json['chapters'];
    if (rawChapters is List) {
      for (final raw in rawChapters) {
        if (raw is! Map) {
          continue;
        }
        final map = Map<String, dynamic>.from(raw);
        final id = _intValue(map['id']);
        if (id == null) {
          continue;
        }
        DateTime parseDate(Object? value) {
          if (value is String) {
            return DateTime.tryParse(value) ??
                DateTime.fromMillisecondsSinceEpoch(0);
          }
          return DateTime.fromMillisecondsSinceEpoch(0);
        }

        chapters.add(
          Chapter(
            id: id,
            novelId: _intValue(map['novelId']) ?? 0,
            volumeId: _intValue(map['volumeId']) ?? 0,
            title: '${map['title'] ?? ''}',
            limitLv: _intValue(map['limitLv']) ?? 0,
            cost: _intValue(map['cost']) ?? 0,
            createdTime: parseDate(map['createdTime']),
            updatedTime: parseDate(map['updatedTime']),
          ),
        );
      }
    }
    final id = _intValue(json['id']);
    if (id == null) {
      return null;
    }
    return Volume(
      id: id,
      title: '${json['title'] ?? ''}',
      chapters: chapters,
    );
  }

  @override
  List<Object?> get props => [id, title, chapters];
}

class Chapter extends Equatable {
  final int id;
  final int novelId;
  final int volumeId;
  final String title;
  final int limitLv;
  final int cost;
  final DateTime createdTime;
  final DateTime updatedTime;

  const Chapter({
    required this.id,
    required this.novelId,
    required this.volumeId,
    required this.title,
    required this.limitLv,
    required this.cost,
    required this.createdTime,
    required this.updatedTime,
  });

  @override
  List<Object?> get props => [
        id,
        novelId,
        volumeId,
        title,
        limitLv,
        cost,
        createdTime.millisecondsSinceEpoch,
        updatedTime.millisecondsSinceEpoch,
      ];
}

int? _intValue(Object? value) {
  if (value is int) {
    return value;
  }
  return int.tryParse('$value');
}

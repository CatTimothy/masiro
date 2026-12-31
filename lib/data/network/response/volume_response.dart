import 'dart:convert';

/// 站点早期作品的数据不完整：数字可能是字符串或 null，时间可能缺失。
/// 单个字段有问题时用默认值，不能让整本书打不开。
int? _int(Object? value) => switch (value) {
      final num number => number.toInt(),
      final String text => int.tryParse(text.trim()),
      _ => null,
    };

DateTime _time(Object? value) =>
    DateTime.tryParse('${value ?? ''}'.trim()) ??
    DateTime.fromMillisecondsSinceEpoch(0);

/// JSON 数组里的对象；空文本、null 都当作没有。站点也可能给以下标为键的
/// 对象，此时取它的值。
Iterable<Map<String, dynamic>> _objects(String text) {
  if (text.trim().isEmpty) {
    return const [];
  }
  final data = json.decode(text);
  final values = switch (data) {
    final List<dynamic> list => list,
    final Map<String, dynamic> map => map.values,
    _ => const <dynamic>[],
  };
  return values.whereType<Map<String, dynamic>>();
}

class VolumeResponse {
  int id;
  String title;
  dynamic describe;

  VolumeResponse({
    required this.id,
    required this.title,
    required this.describe,
  });

  factory VolumeResponse.fromJson(Map<String, dynamic> json) => VolumeResponse(
        id: _int(json['id']) ?? 0,
        title: '${json['title'] ?? ''}',
        describe: json['describe'],
      );
}

List<VolumeResponse> volumeResponseFromJson(String str) =>
    _objects(str).map(VolumeResponse.fromJson).toList();

class ChapterResponse {
  int id;
  int novelId;
  int parentId;
  String title;
  int creator;
  dynamic describe;
  int limitLv;
  int cost;
  int? translator;
  int? porter;
  dynamic proofreader;
  dynamic polish;
  DateTime episodeCreateTime;
  DateTime episodeUpdateTime;

  ChapterResponse({
    required this.id,
    required this.novelId,
    required this.parentId,
    required this.title,
    required this.creator,
    required this.describe,
    required this.limitLv,
    required this.cost,
    required this.translator,
    required this.porter,
    required this.proofreader,
    required this.polish,
    required this.episodeCreateTime,
    required this.episodeUpdateTime,
  });

  factory ChapterResponse.fromJson(Map<String, dynamic> json) =>
      ChapterResponse(
        id: _int(json['id']) ?? 0,
        novelId: _int(json['novel_id']) ?? 0,
        parentId: _int(json['parent_id']) ?? 0,
        title: '${json['title'] ?? ''}',
        creator: _int(json['creator']) ?? 0,
        describe: json['describe'],
        limitLv: _int(json['limit_lv']) ?? 0,
        cost: _int(json['cost']) ?? 0,
        translator: _int(json['translator']),
        porter: _int(json['porter']),
        proofreader: json['proofreader'],
        polish: json['polish'],
        episodeCreateTime: _time(json['episode_create_time']),
        episodeUpdateTime: _time(json['episode_update_time']),
      );
}

List<ChapterResponse> chapterResponseFromJson(String str) =>
    _objects(str).map(ChapterResponse.fromJson).toList();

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

  /// 是否原创；旧缓存没有时为 null。
  final bool? isOriginal;

  /// 连载状态，取值见 `NovelFilter`。
  final String? status;
  final int words;
  final int collections;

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
    this.isOriginal,
    this.status,
    this.words = 0,
    this.collections = 0,
  });


  factory Novel.fromCacheJson(Map<String, dynamic> json) {
    return Novel(
      id: _int(json['id']),
      title: '${json['title'] ?? ''}',
      brief: '${json['brief'] ?? ''}',
      rank: _int(json['rank']),
      coverImg: '${json['coverImg'] ?? ''}',
      author: json['author'] as String?,
      lastUpdated: json['lastUpdated'] as String?,
      lastUpdatedTime: json['lastUpdatedTime'] as String?,
      lvLimit: _int(json['lvLimit']),
      tags: '${json['tags'] ?? ''}',
      r17: json['r17'] == true,
      isOriginal: json['isOriginal'] as bool?,
      status: json['status'] as String?,
      words: _int(json['words']),
      collections: _int(json['collections']),
    );
  }

  Map<String, Object?> toCacheJson() => <String, Object?>{
        'id': id,
        'title': title,
        'brief': brief,
        'rank': rank,
        'coverImg': coverImg,
        'author': author,
        'lastUpdated': lastUpdated,
        'lastUpdatedTime': lastUpdatedTime,
        'lvLimit': lvLimit,
        'tags': tags,
        'r17': r17,
        'isOriginal': isOriginal,
        'status': status,
        'words': words,
        'collections': collections,
      };

  /// [tags] 里的标签：id → 名称。
  ///
  /// 接口的标签拍平后是「id,名称,小说 id,id」依次重复，名称前面就是它的 id。
  Map<String, String> get tagsById {
    final parts = [for (final part in tags.split(',')) part.trim()];
    bool isNumber(String text) => int.tryParse(text) != null;
    return {
      for (var i = 1; i < parts.length; i++)
        if (parts[i].isNotEmpty && !isNumber(parts[i]) && isNumber(parts[i - 1]))
          parts[i - 1]: parts[i],
    };
  }

  static int _int(Object? value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    return int.tryParse('${value ?? ''}') ?? 0;
  }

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
        isOriginal,
        status,
        words,
        collections,
      ];
}

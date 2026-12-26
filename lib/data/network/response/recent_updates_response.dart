import 'package:masiro/misc/html_entities.dart';

/// 最近更新条目。
class RecentUpdateItem {
  const RecentUpdateItem({
    required this.novelId,
    required this.title,
    required this.coverImage,
    required this.chapterContent,
    required this.updatedAt,
    this.levelLimit = 0,
    this.tags = '',
  });

  factory RecentUpdateItem.fromJson(Map<String, dynamic> json) {
    return RecentUpdateItem(
      novelId: json['id'] as int? ?? 0,
      title: decodeHtmlEntities(json['title'] as String? ?? ''),
      coverImage: json['cover_img'] as String? ?? '',
      chapterContent: decodeHtmlEntities(
        json['new_up_content'] as String? ?? '',
      ),
      updatedAt: json['new_up_time'] as String? ?? '',
      levelLimit: json['lv_limit'] as int? ?? 0,
      tags: _recentTags(json['tags']),
    );
  }

  final int novelId;
  final String title;
  final String coverImage;
  final String chapterContent;
  final String updatedAt;
  final int levelLimit;

  /// 站点标签原文（用来判断是否 R17）。
  final String tags;

  /// 本地缓存专用：字段已经过 HTML 实体解码，读回时不能再解码一次。
  factory RecentUpdateItem.fromCacheJson(Map<String, dynamic> json) {
    return RecentUpdateItem(
      novelId: json['novelId'] as int? ?? 0,
      title: json['title'] as String? ?? '',
      coverImage: json['coverImage'] as String? ?? '',
      chapterContent: json['chapterContent'] as String? ?? '',
      updatedAt: json['updatedAt'] as String? ?? '',
      levelLimit: json['levelLimit'] as int? ?? 0,
      tags: json['tags'] as String? ?? '',
    );
  }

  /// 是否带 R17 标签。
  bool get r17 {
    final lower = tags.toLowerCase();
    return lower.contains('r17') ||
        lower.contains('r-18') ||
        lower.contains('r18');
  }

  Map<String, Object?> toCacheJson() => <String, Object?>{
        'novelId': novelId,
        'title': title,
        'coverImage': coverImage,
        'chapterContent': chapterContent,
        'updatedAt': updatedAt,
        'levelLimit': levelLimit,
        'tags': tags,
      };
}

/// `tags` 可能是字符串 / 数组 / 对象数组，统一拍平。
String _recentTags(Object? raw) {
  if (raw == null) {
    return '';
  }
  if (raw is String) {
    return raw;
  }
  if (raw is List) {
    return raw.map(_recentTags).join(',');
  }
  if (raw is Map) {
    return raw.values.map(_recentTags).join(',');
  }
  return raw.toString();
}

/// `admin/recentUpdates` 的响应。
///
/// 服务端返回 `{"code":1,"data":[[...], [...]]}`：`data` 是「数组的数组」，
/// 每组一个板块，第一组即最近更新。
class RecentUpdatesResponse {
  const RecentUpdatesResponse({this.code = 0, this.msg = '', this.groups = const []});

  factory RecentUpdatesResponse.fromJson(Map<String, dynamic> json) {
    final raw = json['data'];
    final groups = <List<RecentUpdateItem>>[];
    if (raw is List) {
      for (final group in raw) {
        if (group is! List) {
          continue;
        }
        groups.add([
          for (final item in group)
            if (item is Map<String, dynamic>) RecentUpdateItem.fromJson(item),
        ]);
      }
    }
    return RecentUpdatesResponse(
      code: json['code'] as int? ?? 0,
      msg: json['msg'] as String? ?? '',
      groups: groups,
    );
  }

  final int code;
  final String msg;
  final List<List<RecentUpdateItem>> groups;

  /// 第一组：最近更新。
  List<RecentUpdateItem> get latestUpdates =>
      groups.isEmpty ? const [] : groups.first;
}

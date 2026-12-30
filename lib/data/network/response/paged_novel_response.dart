class PagedNovelResponse {
  int code;
  String msg;
  List<NovelResponse> novels;
  String page;
  int pages;
  int total;

  PagedNovelResponse({
    required this.code,
    required this.msg,
    required this.novels,
    required this.page,
    required this.pages,
    required this.total,
  });

  factory PagedNovelResponse.fromJson(Map<String, dynamic> json) {
    return PagedNovelResponse(
      code: json['code'],
      msg: json['msg'],
      novels: (json['novels'] as List<dynamic>)
          .map((e) => NovelResponse.fromJson(e))
          .toList(),
      page: json['page'],
      pages: json['pages'],
      total: json['total'],
    );
  }
}

class NovelResponse {
  /// 调试用：第一次解析时记录原始 JSON 的字段名，方便确认 r17 的真实字段。
  static List<String>? lastRawKeys;
  static Object? lastRawR17;

  int id;
  String title;
  String brief;
  int rank;
  String coverImg;
  String? author;
  String? newUpTime;
  String? newUpContent;
  int lvLimit;

  /// 站点标签（原文，可能为空），R17 是其中一个标签。
  String tags;

  /// 是否带 R17 标签。
  bool r17;

  /// 是否原创；接口没给时为 null。
  bool? isOriginal;

  /// 连载状态，取值与筛选表单一致。
  String? status;
  int words;
  int collections;

  NovelResponse({
    required this.id,
    required this.title,
    required this.brief,
    required this.rank,
    required this.coverImg,
    required this.author,
    required this.newUpTime,
    required this.newUpContent,
    required this.lvLimit,
    required this.tags,
    required this.r17,
    this.isOriginal,
    this.status,
    this.words = 0,
    this.collections = 0,
  });

  factory NovelResponse.fromJson(Map<String, dynamic> json) {
    final rawLvLimit = json['lv_limit'];
    final lvLimit = rawLvLimit is String ? int.parse(rawLvLimit) : rawLvLimit;
    final rawR17 = json['r17'] ?? json['is_r17'] ?? json['r18'] ?? json['is_r18'];
    if (lastRawKeys == null) {
      lastRawKeys = json.keys.map((e) => e.toString()).toList();
      lastRawR17 = rawR17;
    }
    final tags = _flattenTags(json['tags']);
    final r17 = rawR17 == 1 ||
        rawR17 == '1' ||
        rawR17 == true ||
        rawR17 == 'true' ||
        _looksR17(tags);
    return NovelResponse(
      id: json['id'],
      title: json['title'],
      brief: json['brief'],
      rank: json['rank'],
      coverImg: json['cover_img'],
      author: json['author'],
      newUpTime: json['new_up_time'],
      newUpContent: json['new_up_content'],
      lvLimit: lvLimit,
      tags: tags,
      r17: r17,
      isOriginal: switch ('${json['is_ori']}') {
        '1' => true,
        '0' => false,
        _ => null,
      },
      status: json['status']?.toString(),
      words: int.tryParse('${json['words']}') ?? 0,
      collections: int.tryParse('${json['collect_nums']}') ?? 0,
    );
  }
}

/// `tags` 可能是字符串、数组或对象数组，统一拍平成一段文本。
String _flattenTags(Object? raw) {
  if (raw == null) {
    return '';
  }
  if (raw is String) {
    return raw;
  }
  if (raw is List) {
    return raw.map(_flattenTags).join(',');
  }
  if (raw is Map) {
    return raw.values.map(_flattenTags).join(',');
  }
  return raw.toString();
}

bool _looksR17(String tags) {
  final lower = tags.toLowerCase();
  return lower.contains('r17') ||
      lower.contains('r-18') ||
      lower.contains('r18');
}

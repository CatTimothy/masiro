import 'package:equatable/equatable.dart';
import 'package:masiro/data/repository/model/volume.dart';

class NovelDetail extends Equatable {
  final NovelDetailHeader header;
  final List<Volume> volumes;
  final int lastReadChapterId;

  const NovelDetail({
    required this.volumes,
    required this.header,
    required this.lastReadChapterId,
  });

  NovelDetail copyWith({
    NovelDetailHeader? header,
    List<Volume>? volumes,
    int? lastReadChapterId,
  }) {
    return NovelDetail(
      header: header ?? this.header,
      volumes: volumes ?? this.volumes,
      lastReadChapterId: lastReadChapterId ?? this.lastReadChapterId,
    );
  }

  Map<String, dynamic> toCacheJson() => {
        'header': header.toCacheJson(),
        'volumes': [for (final volume in volumes) volume.toCacheJson()],
        'lastReadChapterId': lastReadChapterId,
      };

  factory NovelDetail.fromCacheJson(Map<String, dynamic> json) {
    return NovelDetail(
      header: NovelDetailHeader.fromCacheJson(
        json['header'] as Map<String, dynamic>,
      ),
      volumes: [
        for (final raw in json['volumes'] as List)
          if (Volume.fromCacheJson(raw as Map<String, dynamic>)
              case final volume?)
            volume,
      ],
      lastReadChapterId: json['lastReadChapterId'] as int? ?? 0,
    );
  }

  @override
  List<Object?> get props => [header, volumes, lastReadChapterId];
}

class NovelDetailHeader extends Equatable {
  final String title;
  final String author;

  /// 作者名字上的站点链接；没有时为空。
  final String authorUrl;
  final List<String> translators;

  /// 与 [translators] 一一对应的个人主页链接；没有链接的为空。
  final List<String> translatorUrls;

  /// 站点标明的类型，如「原创」；翻译作品为空。
  final String type;
  final String status;
  final String originalBook;
  final String brief;
  final bool isFavorite;
  final String csrfToken;
  final String coverImg;

  /// 站点详情页的补充信息。
  final List<String> tags;
  final int? comments;
  final int? likes;
  final int? collections;
  final int? views;
  final int? words;
  final int? chapterCount;
  final String? updateTitle;
  final String? updateTime;
  final String? originalInfo;

  const NovelDetailHeader({
    required this.title,
    required this.author,
    this.authorUrl = '',
    required this.translators,
    this.translatorUrls = const [],
    this.type = '',
    required this.status,
    required this.originalBook,
    required this.brief,
    required this.isFavorite,
    required this.csrfToken,
    required this.coverImg,
    this.tags = const [],
    this.comments,
    this.likes,
    this.collections,
    this.views,
    this.words,
    this.chapterCount,
    this.updateTitle,
    this.updateTime,
    this.originalInfo,
  });

  /// 不含 [csrfToken]：它是会话凭证，不能落盘，也很快失效。
  Map<String, dynamic> toCacheJson() => {
        'title': title,
        'author': author,
        'authorUrl': authorUrl,
        'translators': translators,
        'translatorUrls': translatorUrls,
        'type': type,
        'status': status,
        'originalBook': originalBook,
        'brief': brief,
        'isFavorite': isFavorite,
        'coverImg': coverImg,
        'tags': tags,
        'comments': comments,
        'likes': likes,
        'collections': collections,
        'views': views,
        'words': words,
        'chapterCount': chapterCount,
        'updateTitle': updateTitle,
        'updateTime': updateTime,
        'originalInfo': originalInfo,
      };

  factory NovelDetailHeader.fromCacheJson(Map<String, dynamic> json) {
    // 没有 type 的旧缓存把热度错位了一格：点赞数存成了评论数，依次类推。
    final shifted = !json.containsKey('type');
    int? count(String key) => json[key] as int?;
    return NovelDetailHeader(
      csrfToken: '',
      type: '${json['type'] ?? ''}',
      title: '${json['title'] ?? ''}',
      author: '${json['author'] ?? ''}',
      authorUrl: '${json['authorUrl'] ?? ''}',
      translators: [
        for (final value in json['translators'] as List? ?? const []) '$value',
      ],
      translatorUrls: [
        for (final value in json['translatorUrls'] as List? ?? const [])
          '$value',
      ],
      status: '${json['status'] ?? ''}',
      originalBook: '${json['originalBook'] ?? ''}',
      brief: '${json['brief'] ?? ''}',
      isFavorite: json['isFavorite'] == true,
      coverImg: '${json['coverImg'] ?? ''}',
      tags: [
        for (final value in json['tags'] as List? ?? const []) '$value',
      ],
      comments: shifted ? null : count('comments'),
      likes: count(shifted ? 'comments' : 'likes'),
      collections: count(shifted ? 'likes' : 'collections'),
      views: count(shifted ? 'collections' : 'views'),
      words: json['words'] as int?,
      chapterCount: json['chapterCount'] as int?,
      updateTitle: json['updateTitle'] as String?,
      updateTime: json['updateTime'] as String?,
      originalInfo: json['originalInfo'] as String?,
    );
  }

  NovelDetailHeader copyWith({
    String? title,
    String? author,
    String? authorUrl,
    List<String>? translators,
    List<String>? translatorUrls,
    String? type,
    String? status,
    String? originalBook,
    String? brief,
    bool? isFavorite,
    String? csrfToken,
    String? coverImg,
    List<String>? tags,
    int? comments,
    int? likes,
    int? collections,
    int? views,
    int? words,
    int? chapterCount,
    String? updateTitle,
    String? updateTime,
    String? originalInfo,
  }) {
    return NovelDetailHeader(
      title: title ?? this.title,
      author: author ?? this.author,
      authorUrl: authorUrl ?? this.authorUrl,
      translators: translators ?? this.translators,
      translatorUrls: translatorUrls ?? this.translatorUrls,
      type: type ?? this.type,
      status: status ?? this.status,
      originalBook: originalBook ?? this.originalBook,
      brief: brief ?? this.brief,
      isFavorite: isFavorite ?? this.isFavorite,
      csrfToken: csrfToken ?? this.csrfToken,
      coverImg: coverImg ?? this.coverImg,
      tags: tags ?? this.tags,
      comments: comments ?? this.comments,
      likes: likes ?? this.likes,
      collections: collections ?? this.collections,
      views: views ?? this.views,
      words: words ?? this.words,
      chapterCount: chapterCount ?? this.chapterCount,
      updateTitle: updateTitle ?? this.updateTitle,
      updateTime: updateTime ?? this.updateTime,
      originalInfo: originalInfo ?? this.originalInfo,
    );
  }

  @override
  List<Object?> get props => [
        title,
        author,
        authorUrl,
        translators,
        translatorUrls,
        type,
        status,
        originalBook,
        brief,
        isFavorite,
        csrfToken,
        coverImg,
        tags,
        comments,
        likes,
        collections,
        views,
        words,
        chapterCount,
        updateTitle,
        updateTime,
        originalInfo,
      ];
}

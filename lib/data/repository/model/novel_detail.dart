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

  @override
  List<Object?> get props => [header, volumes, lastReadChapterId];
}

class NovelDetailHeader extends Equatable {
  final String title;
  final String author;
  final List<String> translators;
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
    required this.translators,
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

  NovelDetailHeader copyWith({
    String? title,
    String? author,
    List<String>? translators,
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
      translators: translators ?? this.translators,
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
        translators,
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

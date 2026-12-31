import 'package:masiro/data/network/response/novel_detail_response.dart';
import 'package:masiro/data/repository/adapter/volume_response_adapter.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';

NovelDetail novelDetailResponseToNovelDetail(NovelDetailResponse d) {
  final header = NovelDetailHeader(
    title: d.header.title,
    author: d.header.author,
    authorUrl: d.header.authorUrl,
    translators: d.header.translators,
    translatorUrls: d.header.translatorUrls,
    type: d.header.type,
    status: d.header.status,
    originalBook: d.header.originalBook,
    brief: d.header.brief,
    isFavorite: d.header.isFavorite,
    csrfToken: d.header.csrfToken,
    coverImg: d.header.coverImg,
    tags: d.header.tags,
    comments: d.header.comments,
    likes: d.header.likes,
    collections: d.header.collections,
    views: d.header.views,
    words: d.header.words,
    chapterCount: d.header.chapterCount,
    updateTitle: d.header.updateTitle,
    updateTime: d.header.updateTime,
    originalInfo: d.header.originalInfo,
  );
  final volumes = volumeResponseToVolumeList(d.volumes, d.chapters);
  return NovelDetail(
    volumes: volumes,
    header: header,
    lastReadChapterId: d.lastReadChapterId,
  );
}

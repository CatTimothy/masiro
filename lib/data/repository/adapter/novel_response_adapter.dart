import 'package:masiro/data/network/response/paged_novel_response.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/misc/html_entities.dart';

Novel novelResponseToNovel(NovelResponse n) {
  return Novel(
    id: n.id,
    title: decodeHtmlEntities(n.title),
    brief: n.brief,
    rank: n.rank,
    coverImg: n.coverImg,
    author: n.author,
    lastUpdated: n.newUpContent,
    lastUpdatedTime: n.newUpTime,
    lvLimit: n.lvLimit,
    tags: n.tags,
    r17: n.r17,
    isOriginal: n.isOriginal,
    status: n.status,
    words: n.words,
    collections: n.collections,
  );
}

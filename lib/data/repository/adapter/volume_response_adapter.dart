import 'package:masiro/data/network/response/volume_response.dart';
import 'package:masiro/data/repository/model/volume.dart';
import 'package:masiro/misc/html_entities.dart';

List<Volume> volumeResponseToVolumeList(
  List<VolumeResponse> volumes,
  List<ChapterResponse> chapters,
) {
  final chapterModels = chapters.map(
    (c) => Chapter(
      id: c.id,
      novelId: c.novelId,
      volumeId: c.parentId,
      // 站点 JSON 里标题带 HTML 实体（如 &#039;），统一解码
      title: decodeHtmlEntities(c.title),
      limitLv: c.limitLv,
      cost: c.cost,
      createdTime: c.episodeCreateTime,
      updatedTime: c.episodeUpdateTime,
    ),
  );
  final volumeModels = volumes.map((v) {
    final chapterList = chapterModels.where((c) => c.volumeId == v.id).toList();
    return Volume(
      id: v.id,
      title: decodeHtmlEntities(v.title),
      chapters: chapterList,
    );
  }).toList();
  return volumeModels;
}

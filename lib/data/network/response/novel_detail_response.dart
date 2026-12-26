import 'package:html/dom.dart';
import 'package:html/parser.dart';
import 'package:masiro/data/network/response/volume_response.dart';

class NovelDetailResponse {
  List<VolumeResponse> volumes;
  List<ChapterResponse> chapters;
  NovelDetailHeaderResponse header;
  int lastReadChapterId;

  NovelDetailResponse({
    required this.volumes,
    required this.chapters,
    required this.header,
    required this.lastReadChapterId,
  });

  factory NovelDetailResponse.fromHtml(String html) {
    final document = parse(html);
    final volumesJson = document.getElementById('f-chapters-json')?.text;
    final List<VolumeResponse> volumes =
        volumesJson != null ? volumeResponseFromJson(volumesJson) : [];
    final chaptersJson = document.getElementById('chapters-json')?.text;
    final List<ChapterResponse> chapters =
        chaptersJson != null ? chapterResponseFromJson(chaptersJson) : [];
    final header = NovelDetailHeaderResponse.fromDocument(document);
    final lastReadChapterId =
        int.parse(document.getElementById('last_read_cid')?.text.trim() ?? '0');
    return NovelDetailResponse(
      volumes: volumes,
      chapters: chapters,
      header: header,
      lastReadChapterId: lastReadChapterId,
    );
  }
}

class NovelDetailHeaderResponse {
  String title;
  String author;
  List<String> translators;
  String status;
  String originalBook;
  String brief;
  bool isFavorite;
  String csrfToken;
  String coverImg;

  /// 标签、热度、字数、更新、原作信息（详情页补全用）。
  List<String> tags;
  int? comments;
  int? likes;
  int? collections;
  int? views;
  int? words;
  int? chapterCount;
  String? updateTitle;
  String? updateTime;
  String? originalInfo;

  NovelDetailHeaderResponse({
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

  factory NovelDetailHeaderResponse.fromDocument(Document document) {
    final querySelector = document.querySelector;
    final querySelectorAll = document.querySelectorAll;
    final title = querySelector('.novel-title')?.text.trim() ?? '';
    final author = querySelector('.author a')?.text.trim() ?? '';
    final translators =
        querySelectorAll('.n-translator a').map((e) => e.text.trim()).toList();
    final status = querySelector('.n-status')?.text.split(':')[1].trim() ?? '';
    final originalBook =
        querySelector('.n-ori')?.text.trim().substring(5) ?? '';
    final brief = querySelector('.brief')?.text.trim() ?? '';
    final isFavorite = querySelector('.btn-collect')
            ?.attributes
            .containsValue('display: none;') ??
        false;
    final csrfToken = querySelector('input.csrf')?.attributes['value'] ?? '';
    final coverElement = querySelector('.img-thumbnail');
    final coverImg = (coverElement?.attributes['data-src'] ??
            coverElement?.attributes['data-original'] ??
            coverElement?.attributes['src'] ??
            '')
        .trim();
    final tags = querySelectorAll('.tags .label')
        .map((e) => e.text.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final hotText = querySelector('.n-hot')?.text ?? '';
    int? matchNumber(String keyword) {
      final match = RegExp('$keyword\\s*(\\d+)').firstMatch(hotText);
      return match == null ? null : int.tryParse(match.group(1)!);
    }
    final comments = matchNumber('评论');
    final likes = matchNumber('点赞');
    final collections = matchNumber('收藏');
    final views = matchNumber('阅读');
    final chaptersText = querySelector('.n-chapters')?.text ?? '';
    final wordsMatch = RegExp(r'(\d+)\s*字').firstMatch(chaptersText);
    final chapterCountMatch = RegExp(r'共\s*(\d+)\s*话').firstMatch(
      chaptersText,
    );
    final updateNode = querySelector('.n-update');
    final updateTitle = updateNode?.querySelector('.nw-a')?.text.trim();
    final updateTime =
        updateNode?.querySelector('.s-font')?.text.trim();
    final originalInfo = querySelector('.n-ori')?.text.trim();
    return NovelDetailHeaderResponse(
      title: title,
      author: author,
      translators: translators,
      status: status,
      originalBook: originalBook,
      brief: brief,
      isFavorite: isFavorite,
      csrfToken: csrfToken,
      coverImg: coverImg,
      tags: tags,
      comments: comments,
      likes: likes,
      collections: collections,
      views: views,
      words: wordsMatch == null ? null : int.tryParse(wordsMatch.group(1)!),
      chapterCount: chapterCountMatch == null
          ? null
          : int.tryParse(chapterCountMatch.group(1)!),
      updateTitle: updateTitle,
      updateTime: updateTime,
      originalInfo: originalInfo,
    );
  }
}

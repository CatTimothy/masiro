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
        int.tryParse(document.getElementById('last_read_cid')?.text.trim() ?? '') ??
            0;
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

  /// 作者名字上的站点链接；没有时为空。
  String authorUrl;
  List<String> translators;

  /// 与 [translators] 一一对应的个人主页链接；没有链接的为空。
  List<String> translatorUrls;

  /// 站点标明的类型，如「原创」；翻译作品没有这一项，为空。
  String type;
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

  factory NovelDetailHeaderResponse.fromDocument(Document document) {
    final querySelector = document.querySelector;
    final querySelectorAll = document.querySelectorAll;
    final title = querySelector('.novel-title')?.text.trim() ?? '';
    final authorNode = querySelector('.author a');
    final author = authorNode?.text.trim() ?? '';
    final authorUrl = authorNode?.attributes['href']?.trim() ?? '';
    final translatorNodes = querySelectorAll('.n-translator a');
    final translators = [for (final e in translatorNodes) e.text.trim()];
    final translatorUrls = [
      for (final e in translatorNodes) e.attributes['href']?.trim() ?? '',
    ];
    // 原创作品在译者的位置写「类型 : 原创」，没有译者链接。
    final typeText = querySelector('.n-translator')?.text.trim() ?? '';
    final type = RegExp('^(类型|類型)').hasMatch(typeText)
        ? _afterLabel(typeText)
        : '';
    final status = _afterLabel(querySelector('.n-status')?.text);
    final originalBook = _afterLabel(querySelector('.n-ori')?.text);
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
    // 站点格式是数字在前：「热度 : 11评论 716点赞 359收藏 1114阅读」。
    int? matchNumber(String keyword) {
      final match =
          RegExp('$_countPattern\\s*$keyword').firstMatch(hotText);
      return _parseCount(match);
    }
    final comments = matchNumber('评论');
    final likes = matchNumber('点赞');
    final collections = matchNumber('收藏');
    final views = matchNumber('阅读');
    final chaptersText = querySelector('.n-chapters')?.text ?? '';
    final wordsMatch = RegExp('$_countPattern\\s*字').firstMatch(chaptersText);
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
      authorUrl: authorUrl,
      translators: translators,
      translatorUrls: translatorUrls,
      type: type,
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
      words: _parseCount(wordsMatch),
      chapterCount: chapterCountMatch == null
          ? null
          : int.tryParse(chapterCountMatch.group(1)!),
      updateTitle: updateTitle,
      updateTime: updateTime,
      originalInfo: originalInfo,
    );
  }
}

/// 数量：可能带千分位逗号，或写成「1.2万」。
const _countPattern = r'(\d[\d,]*(?:\.\d+)?)\s*([万萬wW]?)';

int? _parseCount(RegExpMatch? match) {
  if (match == null) {
    return null;
  }
  final value = double.tryParse(match.group(1)!.replaceAll(',', ''));
  if (value == null) {
    return null;
  }
  return (match.group(2)!.isEmpty ? value : value * 10000).round();
}

/// 「标签：内容」里的内容；没有冒号时返回整段，不能因为格式变了就抛异常
/// 让整个详情页打不开。
String _afterLabel(String? raw) {
  final text = raw?.trim() ?? '';
  final colon = text.indexOf(RegExp('[:：]'));
  return colon < 0 ? text : text.substring(colon + 1).trim();
}

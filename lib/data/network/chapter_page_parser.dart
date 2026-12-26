import 'package:html/parser.dart' as html_parser;
import 'package:masiro/misc/announcement_link.dart';

/// 章节页（正常章节或付费章节）里能反查到的站点链接。
class ChapterPageLinks {
  const ChapterPageLinks({
    required this.novelId,
    required this.chapterId,
  });

  final int? novelId;
  final int? chapterId;
}

/// 从章节页 HTML 中解析书名和当前章节链接。
///
/// 正常章节页有 `#chapters-json`；付费章节页没有目录 JSON，只剩
/// `.error-box .hint` 里的 `novelView?novel_id=...`，章节链接可能是
/// `href=""`（浏览器解析为当前页面 URL）。因此这里同时兼容：
/// - 书名链接里的 novel_id；
/// - 章节链接（空 href 时按当前页面 URL 解析）；
/// - `input.object_id` 里的 chapter_id；
/// - 调用方传入的 chapterId 兜底。
ChapterPageLinks parseChapterPageLinks(
  String html, {
  required int requestedChapterId,
}) {
  final document = html_parser.parse(html);
  final page = 'https://masiro.me/admin/novelReading?cid=$requestedChapterId';
  final pageUri = Uri.parse(page);
  int? novelId;
  int? chapterId;

  final anchors = [
    ...document.querySelectorAll('.error-box .hint a'),
    ...document.querySelectorAll('.hint a'),
  ];
  for (final anchor in anchors) {
    final href = anchor.attributes['href'];
    if (href == null) {
      continue;
    }
    final resolved = href.trim().isEmpty
        ? page
        : pageUri.resolve(href.trim()).toString();
    novelId ??= novelIdFromUrl(resolved);
    chapterId ??= chapterIdFromUrl(resolved);
  }

  if (novelId == null) {
    for (final anchor in document.querySelectorAll('a[href*="novel_id="]')) {
      final href = anchor.attributes['href'];
      if (href == null) {
        continue;
      }
      novelId = novelIdFromUrl(pageUri.resolve(href.trim()).toString());
      if (novelId != null) {
        break;
      }
    }
  }

  chapterId ??= int.tryParse(
    document.querySelector('input.object_id')?.attributes['value'] ?? '',
  );
  return ChapterPageLinks(
    novelId: novelId,
    chapterId: chapterId ?? requestedChapterId,
  );
}

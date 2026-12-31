import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/misc/render.dart';

/// 文内搜索的一条命中，区间是渲染后正文里的绝对 UTF-16 下标。
class ChapterSearchHit {
  const ChapterSearchHit({
    required this.elementIndex,
    required this.start,
    required this.end,
    required this.snippet,
  });

  final int elementIndex;
  final int start;
  final int end;
  final String snippet;
}

/// 在当前渲染内容里找关键词。命中位置直接基于渲染后的文本，避免首行缩进
/// 加/减字符后下标偏移；结果最多 200 条，与高亮范围共用同一套下标。
List<ChapterSearchHit> findChapterSearchHits(
  ChapterContent content,
  String raw,
) {
  final keyword = raw.trim();
  if (keyword.isEmpty) {
    return const <ChapterSearchHit>[];
  }
  final lower = foldWidth(keyword).toLowerCase();
  final hits = <ChapterSearchHit>[];
  for (var i = 0; i < content.elements.length; i++) {
    final element = content.elements[i];
    if (element is! TextContent) {
      continue;
    }
    final text = element.text;
    final haystack = foldWidth(text).toLowerCase();
    var from = 0;
    while (hits.length < 200) {
      final index = haystack.indexOf(lower, from);
      if (index < 0) {
        break;
      }
      final start = (index - 12).clamp(0, text.length).toInt();
      final end =
          (index + keyword.length + 12).clamp(0, text.length).toInt();
      hits.add(
        ChapterSearchHit(
          elementIndex: i,
          start: index,
          end: index + keyword.length,
          snippet: text
              .substring(start, end)
              .replaceAll('\n', ' ')
              .trim(),
        ),
      );
      from = index + keyword.length;
    }
    if (hits.length >= 200) {
      break;
    }
  }
  return hits;
}

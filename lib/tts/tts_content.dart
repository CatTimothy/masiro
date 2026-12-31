import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/misc/render.dart';
import 'package:masiro/tts/core/reader_tts_core.dart';

/// 左右分页的页边界：pageIndex 页从 (elementIndex, characterIndex) 开始。
class TtsPageBoundary {
  const TtsPageBoundary({
    required this.pageIndex,
    required this.elementIndex,
    required this.characterIndex,
  });

  final int pageIndex;
  final int elementIndex;
  final int characterIndex;
}

/// 把 Masiro 的章节元素转换成朗读块。图片、空白元素仍保留 blockIndex，但
/// [adaptReaderBlocksToTts] 会跳过不可朗读的块；这样分段仍能回查原文位置。
List<TtsReaderBlock> ttsReaderBlocksForChapter(ChapterDetail detail) {
  final blocks = _ttsReaderBlocksForElements(detail.content.elements);
  if (blocks.isEmpty && detail.textContent.trim().isNotEmpty) {
    blocks.add(TtsReaderBlock(text: detail.textContent, blockIndex: 0));
  }
  return blocks;
}

List<TtsReaderBlock> _ttsReaderBlocksForElements(
  List<ChapterContentElement> elements,
) {
  final blocks = <TtsReaderBlock>[];
  for (var index = 0; index < elements.length; index++) {
    final element = elements[index];
    if (element is TextContent) {
      blocks.add(TtsReaderBlock(
        text: restoreHalfWidth(element.text),
        blockIndex: index,
      ));
    } else if (element is HeadingContent) {
      blocks.add(TtsReaderBlock(
        text: restoreHalfWidth(element.text),
        blockIndex: index,
      ));
    }
  }
  return blocks;
}

List<TtsSegment> ttsSegmentsForChapter(
  ChapterDetail detail, {
  List<TtsPageBoundary> pageBoundaries = const [],
}) =>
    adaptReaderBlocksToTts(ttsReaderBlocksForChapter(detail));

List<TtsSegment> ttsSegmentsForContent(
  ChapterContent content, {
  List<TtsPageBoundary> pageBoundaries = const [],
}) =>
    adaptReaderBlocksToTts(_ttsReaderBlocksForElements(content.elements));

/// 把一个按句切好的 TTS 段在左右分页边界处再切开，并写入 pageIndex。
/// 这样一句话跨第 1/2 页时，第 1 页部分读完就能翻页，而不是等整句音频结束。
List<TtsSegment> splitTtsSegmentsByPage(
  List<TtsSegment> segments,
  List<TtsPageBoundary> boundaries,
) {
  if (segments.isEmpty || boundaries.isEmpty) return segments;
  final ordered = [...boundaries]
    ..sort((a, b) {
      final byPage = a.pageIndex.compareTo(b.pageIndex);
      if (byPage != 0) return byPage;
      final byElement = a.elementIndex.compareTo(b.elementIndex);
      return byElement != 0
          ? byElement
          : a.characterIndex.compareTo(b.characterIndex);
    });
  int pageFor(int elementIndex, int characterIndex) {
    var page = ordered.first.pageIndex;
    for (final boundary in ordered) {
      if (boundary.elementIndex < elementIndex ||
          (boundary.elementIndex == elementIndex &&
              boundary.characterIndex <= characterIndex)) {
        page = boundary.pageIndex;
      } else {
        break;
      }
    }
    return page;
  }

  final result = <TtsSegment>[];
  for (final segment in segments) {
    final startPage = pageFor(segment.blockIndex, segment.startOffset);
    final cuts = ordered
        .where((b) =>
            b.elementIndex == segment.blockIndex &&
            b.characterIndex > segment.startOffset &&
            b.characterIndex < segment.endOffset)
        .map((b) => b.characterIndex)
        .toSet()
        .toList()
      ..sort();
    var cursor = segment.startOffset;
    var page = startPage;
    for (final cut in cuts) {
      if (cut <= cursor) continue;
      final part = segment.text.substring(cursor - segment.startOffset, cut - segment.startOffset);
      result.add(TtsSegment(
        blockIndex: segment.blockIndex,
        startOffset: cursor,
        endOffset: cut,
        text: part,
        pageIndex: page,
      ));
      cursor = cut;
      page = pageFor(segment.blockIndex, cursor);
    }
    if (cursor < segment.endOffset) {
      result.add(TtsSegment(
        blockIndex: segment.blockIndex,
        startOffset: cursor,
        endOffset: segment.endOffset,
        text: segment.text.substring(cursor - segment.startOffset),
        pageIndex: page,
      ));
    }
  }
  return List.unmodifiable(result);
}

bool ttsChapterHasSpeech(ChapterDetail detail) =>
    ttsSegmentsForChapter(detail).isNotEmpty;

/// 从分页顶部开始朗读：如果当前页开头位于上一页开始的句子中间，跳过该句，
/// 从本页第一个真正开始的 TTS 段读起；找不到时退回包含位置的段。
int ttsStartIndexForPageStart(
  List<TtsSegment> segments,
  ReadPosition position,
) {
  final elementIndex = position.elementIndex;
  final character = position.elementCharacterIndex ?? 0;
  for (var i = 0; i < segments.length; i++) {
    final segment = segments[i];
    if (segment.blockIndex > elementIndex ||
        (segment.blockIndex == elementIndex &&
            segment.startOffset >= character)) {
      return i;
    }
  }
  return ttsStartIndexForPosition(segments, position);
}

/// 当前阅读位置所在的 TTS 分段。优先找同一元素内包含字符位置的分段；
/// 找不到时退回该元素之前最近的分段；都没有则从第一段开始。
int ttsStartIndexForPosition(
  List<TtsSegment> segments,
  ReadPosition position,
) {
  if (segments.isEmpty) return 0;
  final elementIndex = position.elementIndex;
  final character = position.elementCharacterIndex ?? 0;
  var nearest = 0;
  for (var i = 0; i < segments.length; i++) {
    final segment = segments[i];
    if (segment.blockIndex < elementIndex) {
      nearest = i;
      continue;
    }
    if (segment.blockIndex > elementIndex) {
      break;
    }
    if (character >= segment.startOffset && character < segment.endOffset) {
      return i;
    }
    if (character >= segment.endOffset) {
      nearest = i;
    }
  }
  return nearest;
}

import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/tts/core/reader_tts_core.dart';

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
        text: element.text,
        blockIndex: index,
      ));
    } else if (element is HeadingContent) {
      blocks.add(TtsReaderBlock(
        text: element.text,
        blockIndex: index,
      ));
    }
  }
  return blocks;
}

List<TtsSegment> ttsSegmentsForChapter(ChapterDetail detail) =>
    adaptReaderBlocksToTts(ttsReaderBlocksForChapter(detail));

List<TtsSegment> ttsSegmentsForContent(ChapterContent content) =>
    adaptReaderBlocksToTts(_ttsReaderBlocksForElements(content.elements));

bool ttsChapterHasSpeech(ChapterDetail detail) =>
    ttsSegmentsForChapter(detail).isNotEmpty;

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

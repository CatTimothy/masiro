import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/tts/core/reader_tts_core.dart';

void main() {
  List<TtsSegment> segmentsOf(String text) {
    return adaptReaderBlocksToTts([
      TtsReaderBlock(text: text, blockIndex: 0),
    ]);
  }

  test('句末闭合引号留在当前段，避免高亮漏标点', () {
    final segments = segmentsOf('真的会让人有些心累噗噗嗤！」');

    expect(segments, hasLength(1));
    expect(segments.single.text, '真的会让人有些心累噗噗嗤！」');
    expect(segments.single.endOffset, '真的会让人有些心累噗噗嗤！」'.length);
  });

  test('句末闭合方括号留在当前段', () {
    final segments = segmentsOf('用的那对翅膀。］');

    expect(segments, hasLength(1));
    expect(segments.single.text, '用的那对翅膀。］');
  });

  test('下一句开头的引号不会被上一句吞掉', () {
    final segments = segmentsOf('第一句！「第二句」');

    expect(segments.map((segment) => segment.text).toList(), [
      '第一句！',
      '「第二句」',
    ]);
  });

  test('连续句末符号后的闭合标点一次吸收', () {
    final segments = segmentsOf('真的吗……？！」');

    expect(segments, hasLength(1));
    expect(segments.single.text, '真的吗……？！」');
  });
}

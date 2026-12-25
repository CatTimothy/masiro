import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/bloc/screen/reader/reader_screen_state.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/ui/screens/reader/reader_screen.dart';

void main() {
  final state = ReaderScreenLoadedState(
    chapterDetail: ChapterDetail(
      chapterId: 1,
      title: '第一章',
      content: ChapterContent(
        elements: <ChapterContentElement>[TextContent(text: '正文')],
      ),
      textContent: '正文',
      csrfToken: '',
      volumes: const [],
      paymentInfo: null,
    ),
    position: startPosition,
    fontSize: 16,
  );

  test('改字号会让缓存的正文失效（上下滚动模式字号回归）', () {
    expect(
      readerBodyStateKey(state.copyWith(fontSize: 24)),
      isNot(readerBodyStateKey(state)),
    );
  });

  test('改行高会让缓存的正文失效', () {
    final settings = state.readerSettings.copyWith(lineHeight: 2);
    expect(
      readerBodyStateKey(state.copyWith(readerSettings: settings)),
      isNot(readerBodyStateKey(state)),
    );
  });

  test('只切换顶栏底栏时继续复用正文', () {
    expect(
      readerBodyStateKey(state.copyWith(isHudVisible: true)),
      readerBodyStateKey(state),
    );
  });
}

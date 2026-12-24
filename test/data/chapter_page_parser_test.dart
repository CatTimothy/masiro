import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/chapter_page_parser.dart';

void main() {
  test('付费章节页从书名链接和 object_id 解析 novelId/chapterId', () {
    const html = '''
<div class="error-box">
  <div class="hint">
    <p>书名：<a href="/admin/novelView?novel_id=327">王女与做奴隶的我</a></p>
    <p>章节：<a href="">第三章 莫名感觉心怦怦、气鼓鼓</a></p>
  </div>
  <img src="/images/nopay.webp" alt="打钱.png">
  <p class="hint-btn pay">立即打钱</p>
</div>
<input type="hidden" value="5" class="cost">
<input type="hidden" value="22611" class="object_id">
''';
    final links = parseChapterPageLinks(html, requestedChapterId: 22611);
    expect(links.novelId, 327);
    expect(links.chapterId, 22611);
  });

  test('章节链接为空时按当前页面 URL 解析 cid', () {
    const html = '''
<div class="hint">
  <p>书名：<a href="/admin/novelView?novel_id=327">书名</a></p>
  <p>章节：<a href="">第三章</a></p>
</div>
''';
    final links = parseChapterPageLinks(html, requestedChapterId: 22611);
    expect(links.novelId, 327);
    expect(links.chapterId, 22611);
  });

  test('普通页面没有付费提示链接时返回入参 chapterId', () {
    final links = parseChapterPageLinks(
      '<div class="nvl-content">正文</div>',
      requestedChapterId: 123,
    );
    expect(links.novelId, isNull);
    expect(links.chapterId, 123);
  });
}

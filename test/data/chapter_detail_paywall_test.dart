import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/response/chapter_detail_response.dart';
import 'package:masiro/data/repository/adapter/chapter_detail_response_adapter.dart';

void main() {
  test('付费章节页解析书名、章节、打钱图和价格', () {
    const html = '''
<div class="error-box">
  <div class="hint">
    <p>书名：<a href="/admin/novelView?novel_id=327">王女与做奴隶的我 ～于异世界萌发的百合之花～</a></p>
    <p>章节：<a href="">第三章　莫名感觉心怦怦、气鼓鼓</a></p>
  </div>
  <img src="/images/nopay.webp" alt="打钱.png">
  <p class="hint-btn pay">立即打钱</p>
</div>
<input type="hidden" value="5" class="cost">
<input type="hidden" value="2" class="type">
<input type="hidden" value="22611" class="object_id">
<input type="hidden" value="test-token" class="csrf">
''';
    final response = ChapterDetailResponse.fromHtml(html);
    expect(response.paymentInfo, isNotNull);
    expect(response.paymentInfo!.cost, 5);
    expect(response.paymentInfo!.type, 2);
    expect(response.paymentInfo!.chapterId, 22611);
    expect(response.paywallNovelTitle, contains('王女与做奴隶的我'));
    expect(response.paywallChapterTitle, contains('第三章'));
    expect(response.paywallImageUrl, '/images/nopay.webp');
    expect(response.csrfToken, 'test-token');

    final detail = chapterDetailResponseToChapterDetail(response);
    expect(detail.paymentInfo!.cost, 5);
    expect(detail.paywallNovelTitle, contains('王女与做奴隶的我'));
    expect(detail.paywallChapterTitle, contains('第三章'));
    expect(detail.paywallImageUrl, '/images/nopay.webp');
  });
}

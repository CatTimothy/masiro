import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/response/chapter_detail_response.dart';

void main() {
  test('等级限制页被识别为 levelLimited，并解析所需等级', () {
    const html = '''
<html><body>
  <div class="error-box">
    <p>小孩子不能看</p>
    <p>等级 3 以上用户才能访问，将消耗 10G</p>
  </div>
</body></html>
''';
    final response = ChapterDetailResponse.fromHtml(html);
    expect(response.levelLimited, isTrue);
    expect(response.requiredLevel, 3);
  });

  test('正常正文里出现等级文字不会被误判为等级限制', () {
    const html = '''
<html><body>
  <div class="nvl-content">这里只是正文，提到等级 3 以上。</div>
</body></html>
''';
    final response = ChapterDetailResponse.fromHtml(html);
    expect(response.levelLimited, isFalse);
    expect(response.requiredLevel, isNull);
  });
}

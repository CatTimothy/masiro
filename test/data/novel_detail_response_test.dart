import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/response/novel_detail_response.dart';
import 'package:masiro/data/repository/adapter/novel_detail_response_adapter.dart';

void main() {
  String page(String details) => '<div class="novel-title">书名</div>$details';

  test('解析作者链接、热度与字数', () {
    final header = novelDetailResponseToNovelDetail(
      NovelDetailResponse.fromHtml(
        page(
          '<div class="author">作者：<a href="/admin/userCenterShow?user_id=7">甲</a></div>'
          '<div class="n-translator"><a>译者</a></div>'
          '<div class="n-status">状态:连载中</div>'
          '<div class="n-hot">热度：12 评论 1,234 点赞 收藏 1.2万 阅读 98765</div>'
          '<div class="n-hot2"></div>'
          '<div class="n-chapters">字数：123,456字，共 78 话</div>'
          '<div class="n-ori">原作信息：某网站</div>',
        ),
      ),
    ).header;
    expect(header.author, '甲');
    expect(header.authorUrl, '/admin/userCenterShow?user_id=7');
    expect(header.status, '连载中');
    expect(header.originalBook, '某网站');
    expect(header.collections, 12000);
    expect(header.views, 98765);
    expect(header.words, 123456);
    expect(header.chapterCount, 78);
    expect(header.isOriginal, isFalse);
  });

  test('标签格式变化时不抛异常', () {
    final header = NovelDetailResponse.fromHtml(
      page(
        '<div class="n-status">完结</div><div class="n-ori">原创</div>',
      ),
    ).header;
    expect(header.status, '完结');
    expect(header.originalBook, '原创');
    expect(header.authorUrl, isEmpty);
  });
}

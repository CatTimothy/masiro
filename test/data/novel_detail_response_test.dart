import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/response/novel_detail_response.dart';
import 'package:masiro/data/repository/adapter/novel_detail_response_adapter.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';
import 'package:masiro/misc/url.dart';

void main() {
  String page(String details) => '<div class="novel-title">书名</div>$details';

  test('解析作者链接、热度与字数', () {
    final header = novelDetailResponseToNovelDetail(
      NovelDetailResponse.fromHtml(
        page(
          '<div class="author">作者：<a href="/admin/userCenterShow?user_id=7">甲</a></div>'
          '<div class="n-translator"><a href="/admin/userCenterShow?user_id=9">译者</a></div>'
          '<div class="n-status">状态:连载中</div>'
          '<div class="n-hot">热度：12评论 1,234点赞 1.2万收藏 98765阅读</div>'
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
    expect(header.comments, 12);
    expect(header.likes, 1234);
    expect(header.collections, 12000);
    expect(header.views, 98765);
    expect(header.words, 123456);
    expect(header.chapterCount, 78);
    expect(header.translators, ['译者']);
    expect(header.translatorUrls, ['/admin/userCenterShow?user_id=9']);
    expect(header.type, isEmpty);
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

  test('早期作品的章节数据不完整时仍能打开', () {
    final detail = novelDetailResponseToNovelDetail(
      NovelDetailResponse.fromHtml(
        page(
          '<div id="last_read_cid"></div>'
          '<div id="f-chapters-json">[{"id":"1","title":null}]</div>'
          '<div id="chapters-json">[{"id":2,"novel_id":"34","parent_id":"1",'
          '"title":"第一话","creator":null,"limit_lv":null,"cost":null,'
          '"episode_create_time":null,'
          '"episode_update_time":"0000-00-00 00:00:00"}]</div>',
        ),
      ),
    );
    expect(detail.lastReadChapterId, 0);
    expect(detail.volumes.single.chapters.single.id, 2);
    expect(detail.volumes.single.chapters.single.title, '第一话');
    for (final empty in ['', 'null', '[]']) {
      expect(
        NovelDetailResponse.fromHtml(
          page('<div id="f-chapters-json">$empty</div>'
              '<div id="chapters-json">$empty</div>'),
        ).volumes,
        isEmpty,
      );
    }
  });

  test('封面已经是完整网址时不再加站点前缀', () {
    expect('/a.jpg'.toUrl(), 'https://masiro.me/a.jpg');
    expect('https://i.example.com/a.jpg'.toUrl(), 'https://i.example.com/a.jpg');
    expect('//i.example.com/a.jpg'.toUrl(), 'https://i.example.com/a.jpg');
  });

  // 与站点真实页面的格式一致。
  test('原创作品：类型写在译者的位置，热度是数字在前', () {
    final header = novelDetailResponseToNovelDetail(
      NovelDetailResponse.fromHtml(
        page(
          '<div class="n-translator">类型 : 原创</div>'
          '<div class="n-hot">热度 : 11评论 716点赞 359收藏 1114阅读</div>'
          '<div class="n-chapters">字数 : 2810337字共117话</div>',
        ),
      ),
    ).header;
    expect(header.type, '原创');
    expect(header.translators, isEmpty);
    expect(
      [header.comments, header.likes, header.collections, header.views],
      [11, 716, 359, 1114],
    );
    expect([header.words, header.chapterCount], [2810337, 117]);
    expect(NovelDetailHeader.fromCacheJson(header.toCacheJson()), header);
  });

  test('旧缓存里错位的热度读取时归位', () {
    final header = NovelDetailHeader.fromCacheJson(const {
      'title': '书名',
      'comments': 716,
      'likes': 359,
      'collections': 1114,
      'views': null,
    });
    expect(
      [header.comments, header.likes, header.collections, header.views],
      [null, 716, 359, 1114],
    );
  });
}

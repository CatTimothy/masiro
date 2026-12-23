import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/announcement_parser.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/html_linkify.dart';

void main() {
  test('公告列表解析标题、摘要、时间和 ann_id', () {
    const html = '''
<div class="layui-collapse">
  <div class="layui-colla-item">
    <h2 class="layui-colla-title">
      [2023.01.01] 用户指引与常见问题解答
      <data-time time="1740135233"></data-time>
    </h2>
    <div class="layui-colla-content layui-show">
      给我认真看，上面提到的问题再问就把你们都变成猫娘
      <a href="/admin/announcementPage?ann_id=20">查看全部</a>
    </div>
  </div>
  <div class="layui-colla-item">
    <h2 class="layui-colla-title">
      [2022.12.28]接坑申请指南
      <data-time time="1672651772"></data-time>
    </h2>
    <div class="layui-colla-content"><a href="/admin/announcementPage?ann_id=78">查看全部</a></div>
  </div>
</div>
''';
    final items = parseAnnouncementList(html);
    expect(items, hasLength(2));
    expect(items.first.id, 20);
    expect(items.first.title, '[2023.01.01] 用户指引与常见问题解答');
    expect(items.first.summary, contains('变成猫娘'));
    expect(items.first.summary, isNot(endsWith('查看全部')));
    expect(items.first.publishedAt!.millisecondsSinceEpoch, 1740135233000);
    expect(items.last.id, 78);
    expect(items.last.summary, isEmpty);
  });

  test('公告详情解析标题、作者、时间和正文 HTML', () {
    const html = '''
<section class="content">
  <div class="card">
    <div class="card-head">[2023.01.01] 用户指引与常见问题解答</div>
    <div class="author">名纸 <data-time time="1740135233"></data-time></div>
    <div class="card-body">
      <h4><p>欢迎你来到真白大家庭！</p></h4>
      <p>详细规则 see <a href="https://masiro.me/admin/announcementPage?ann_id=69">这里</a>。</p>
    </div>
  </div>
</section>
''';
    final detail = parseAnnouncementDetail(html, announcementId: 20);
    expect(detail, isNotNull);
    expect(detail!.id, 20);
    expect(detail.title, '[2023.01.01] 用户指引与常见问题解答');
    expect(detail.author, '名纸');
    expect(detail.publishedAt!.millisecondsSinceEpoch, 1740135233000);
    expect(detail.contentHtml, contains('欢迎你来到真白大家庭'));
    expect(detail.contentHtml, contains('ann_id=69'));
  });

  test('公告分享链接与带标题文案', () {
    expect(
      announcementShareLink(20),
      'https://masiro.me/admin/announcementPage?ann_id=20',
    );
    expect(
      announcementShareText(id: 20, title: '[2023.01.01] 用户指引与常见问题解答'),
      '[2023.01.01] 用户指引与常见问题解答\n'
      'https://masiro.me/admin/announcementPage?ann_id=20',
    );
    expect(
      announcementShareText(id: 20),
      'https://masiro.me/admin/announcementPage?ann_id=20',
    );
  });

  test('公告正文裸链接转成超链接，已有 a 不重复包裹', () {
    const html = '''
<p>Discord：https://discord.gg/dkvTGSBxf9<br>
短链：masi.ro/n83<br>
<a href="https://masiro.me/admin/announcementPage?ann_id=69">公告链接</a></p>
''';
    final linked = linkifyHtmlUrls(html);
    expect(
      linked,
      contains(
        '<a href="https://discord.gg/dkvTGSBxf9">'
        'https://discord.gg/dkvTGSBxf9</a>',
      ),
    );
    expect(
      linked,
      contains('<a href="https://masi.ro/n83">masi.ro/n83</a>'),
    );
    expect(
      RegExp(
        r'<a href="https://masiro\.me/admin/announcementPage\?ann_id=69">',
      ).allMatches(linked).length,
      1,
    );
  });

  test('站内/小说链接识别', () {
    expect(
      novelIdFromUrl('https://masiro.me/admin/novelView?novel_id=83'),
      83,
    );
    expect(novelIdFromUrl('https://masi.ro/n83'), 83);
    expect(novelIdFromUrl('https://masiro.ro/n83'), 83);
    expect(
      isMasiroInternalUrl('https://masiro.me/admin/forum?forum_id=1'),
      isTrue,
    );
    expect(isMasiroInternalUrl('https://discord.gg/dkvTGSBxf9'), isFalse);
  });

  test('非公告页不误判', () {
    expect(parseAnnouncementDetail('<title>Just a moment...</title>', announcementId: 20), isNull);
    expect(announcementIdFromUrl('/admin/announcementPage?ann_id=12'), 12);
    expect(announcementIdFromUrl('https://masiro.me/admin/announcementPage?ann_id=13'), 13);
    expect(isAnnouncementListUrl('https://masiro.me/admin/announcementListShow'), isTrue);
  });
}

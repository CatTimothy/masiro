import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/notice_center_parser.dart';
import 'package:masiro/data/repository/model/notice_center.dart';

void main() {
  test('novel update decodes HTML entities and uses collection title', () {
    final items = parseNovelUpdateList({
      'collections': [
        {'id': 1304, 'title': '香格里拉'},
      ],
      'novelUpdateList': [
        [
          100235,
          1304,
          'EX(20&#43;).渡过深渊的人们②',
          '最新章节',
          '2026-12-21 20:00:00',
        ],
      ],
    });

    expect(items, hasLength(1));
    final item = items.single;
    expect(item.tab, NoticeTab.novelUpdate);
    expect(item.novelId, 1304);
    expect(item.novelTitle, '香格里拉');
    expect(item.content, contains('《香格里拉》'));
    expect(item.content, contains('EX(20+).渡过深渊的人们②'));
    expect(item.content, isNot(contains('&#43;')));
    expect(item.targetUrl, '/admin/novelReading?cid=100235');
  });

  test('novel updates not in collections are filtered out', () {
    final items = parseNovelUpdateList({
      'collections': [
        {'id': 1304, 'title': '香格里拉'},
      ],
      'novelUpdateList': [
        [100235, 1304, '标题', '', '2026-12-21 20:00:00'],
        [100236, 9999, '别的小说', '', '2026-12-21 20:00:00'],
      ],
    });
    expect(items, hasLength(1));
    expect(items.single.novelId, 1304);
  });

  test('novel title map also accepts numeric-key maps', () {
    final items = parseNovelUpdateList({
      'collections': {'1304': '香格里拉'},
      'novelUpdateList': [
        [100235, 1304, '标题', '', '2026-12-21 20:00:00'],
      ],
    });

    expect(items.single.novelTitle, '香格里拉');
    expect(items.single.content, contains('《香格里拉》'));
  });

  test('novel collections keep id even when title is missing', () {
    final collections = parseNovelCollections({
      'collections': [
        {'id': 1, 'title': '甲'},
        {'id': 2, 'name': ''},
      ],
    });
    expect(collections[1], '甲');
    expect(collections[2], '');
    expect(collections.keys, containsAll(<int>[1, 2]));
  });

  test('system message page parses title, content and link', () {
    final page = parseSystemNoticePage({
      'code': 1,
      'page': '1',
      'pages': '1',
      'total': '1',
      'html':
          '<a href="/admin/announcementListShow"><div class="sys-notice">'
          '<div class="notice_details"><div><span class="notice_name">系统公告</span>'
          '<span class="time" data-time="1700000000"></span></div>'
          '<div class="sys_notice_content">内容 &amp; 说明</div></div></div></a>',
    });

    expect(page.items, hasLength(1));
    expect(page.items.single.title, '系统公告');
    expect(page.items.single.content, '内容 & 说明');
    expect(page.items.single.targetUrl, '/admin/announcementListShow');
    expect(page.items.single.createdAt, isNotNull);
  });

  test('reply message page parses user, content, context and source link', () {
    final page = parseReplyNoticePage({
      'code': 1,
      'page': '1',
      'pages': '1',
      'total': '1',
      'html': '''
  <div class="notice" data-id="88">
    <div class="imgdiv avatar-box" data-uid="52331">
      <img class="avatar" src="/images/avatar.webp?quality=10" />
    </div>
    <div class="notice_details">
      <div><span class="notice_name">abec123</span><span class="time" data-time="1700000000"></span></div>
      <div class="notice_content">回复内容 &#43;</div>
      <div class="reply-object">原评论</div>
      <div class="from-area"><a href="/admin/novelReading?cid=100235">来自小说</a></div>
    </div>
  </div>
''',
    });

    expect(page.items, hasLength(1));
    final item = page.items.single;
    expect(item.userId, 52331);
    expect(item.userName, 'abec123');
    expect(item.content, '回复内容 +');
    expect(item.contextText, contains('原评论'));
    expect(item.targetUrl, '/admin/novelReading?cid=100235');
  });

  test('middle source reads from_area data attributes', () {
    expect(
      parseNoticeMiddleSourceUrl(
        '<span class="from_area" data-nid="70" data-cid="65033" '
        'data-pid="0" data-type="2">来自小说</span>',
      ),
      '/admin/novelReading?cid=65033',
    );
    expect(
      parseNoticeMiddleSourceUrl(
        '<span class="from_area" data-nid="70" data-type="1">来自小说</span>',
      ),
      '/admin/novelView?novel_id=70',
    );
    expect(
      parseNoticeMiddleSourceUrl(
        '<span class="from_area" data-pid="88" data-type="3">来自帖子</span>',
      ),
      '/admin/post?post_id=88',
    );
  });

  test('middle source handles reordered query and script URLs', () {
    expect(
      parseNoticeMiddleSourceUrl(
        '<a href="/admin/novelReading?page=2&cid=100235">来自</a>',
      ),
      '/admin/novelReading?page=2&cid=100235',
    );
    expect(
      parseNoticeMiddleSourceUrl(
        "<div onclick=\"location.href='/admin/novelReading?cid=100235'\">来自</div>",
      ),
      '/admin/novelReading?cid=100235',
    );
  });

  test('middle page exposes roll_to target and parent comment', () {
    const html = '''
<div class="from-nav"><span class="from_area" data-nid="70" data-cid="65033" data-pid="0" data-type="2"></span></div>
<div class="notice_content" data-id="910142" data-top="0"></div>
<input type="hidden" name="roll_to" id="roll_to" value="945214">
<input type="hidden" name="type" id="type" value="2">
<div class="notice_content" data-id="945214" data-top="910142"></div>
''';
    final info = parseNoticeMiddleInfo(html);
    expect(info.url, '/admin/novelReading?cid=65033');
    expect(info.type, 2);
    expect(info.novelId, 70);
    expect(info.chapterId, 65033);
    expect(info.commentId, 945214);
    expect(info.topCommentId, 910142);
  });

  test('myNotice unread breakdown prefers server counters', () {
    final counts = parseUnreadNoticeBreakdown(<String, dynamic>{
      'sys_unread_num': 2,
      'notice_unread_num': 3,
      'sys': <Map<String, dynamic>>[
        <String, dynamic>{'is_read': false},
      ],
      'notice': <Map<String, dynamic>>[
        <String, dynamic>{'is_read': true},
      ],
    });
    expect(counts.system, 2);
    expect(counts.reply, 3);
  });

  test('myNotice unread breakdown falls back to per-item read flags', () {
    final counts = parseUnreadNoticeBreakdown(<String, dynamic>{
      'sys': <Map<String, dynamic>>[
        <String, dynamic>{'is_read': false},
        <String, dynamic>{'is_read': true},
      ],
      'notice': <Map<String, dynamic>>[
        <String, dynamic>{'is_read': 0},
        <String, dynamic>{'is_read': 0},
      ],
    });
    expect(counts.system, 1);
    expect(counts.reply, 2);
  });

  test('system message id is stable when no server id is provided', () {
    final payload = <String, dynamic>{
      'code': 1,
      'page': '1',
      'pages': '1',
      'total': '1',
      'html':
          '<a href="/admin/announcementListShow"><div class="sys-notice">'
          '<div class="notice_details"><div><span class="notice_name">系统公告</span>'
          '<span class="time" data-time="1700000000"></span></div>'
          '<div class="sys_notice_content">内容</div></div></div></a>',
    };
    final first = parseSystemNoticePage(payload).items.single.id;
    final second = parseSystemNoticePage(payload).items.single.id;
    expect(first, second);
    expect(first, startsWith('system-'));
  });

  test('middle page source link is extracted for native comments', () {
    const html = '''
    <div>
      <a href="/admin/noticeCenter">消息列表</a>
      <a href="/admin/novelReading?cid=100235">来自小说《香格里拉》</a>
    </div>
    ''';
    expect(
      parseNoticeMiddleSourceUrl(html),
      '/admin/novelReading?cid=100235',
    );
  });
}

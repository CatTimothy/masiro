import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/forum_parser.dart';
import 'package:masiro/data/network/response/paged_comment_response.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/forum_comment_read.dart';
import 'package:masiro/misc/forum_like.dart';

void main() {
  test('论坛列表解析卡片与分页', () {
    const html = '''
<div id="forum-list-body">
  <a href="/admin/forum?forum_id=38"><div class="forum-box" data-id="38">
    <div class="f-box-left"><img class="f-logo" src="/a.webp"></div>
    <div class="f-box-right"><div class="f-name">香格里拉</div>
    <div class="f-brief">简介 &amp; 说明</div></div>
  </div></a>
</div>
<ul class="pagination">
  <li><a class="page-link" href="https://masiro.me/admin/forumList?type=2&amp;page=1">1</a></li>
  <li class="active"><span class="page-link">2</span></li>
  <li><a class="page-link" href="https://masiro.me/admin/forumList?type=2&amp;page=4">4</a></li>
</ul>
''';
    final data = parseForumListPage(html, page: 2);
    expect(data.forums, hasLength(1));
    expect(data.forums.single.id, 38);
    expect(data.forums.single.title, '香格里拉');
    expect(data.forums.single.brief, '简介 & 说明');
    expect(data.forums.single.coverUrl, '/a.webp');
    expect(data.page, 2);
    expect(data.totalPages, 4);
  });

  test('论坛头解析统计、关注、置顶与 token', () {
    const html = '''
<meta name="csrf-token" content="token-1">
<div class="forum-title">《香格里拉》</div>
<div class="forum-background" style="--bg-image: url(/cover.webp);"></div>
<div class="cover"><img src="/cover50.webp"></div>
<span class="follow-info">11549关注 <span>735</span>帖子 425381阅读
  <span id="refinements-counts" style="display:none;">13</span></span>
<span class="follow-btn" data-id="38" style=" display: none; ">+ 关注</span>
<span class="unfollow-btn" data-id="38" style="">已关注</span>
<input class="share-hide" value="https://masi.ro/f38">
<div class="sticky"><div class="top-group-div">
  <span class="top-tips" data-id="27766">總之，新來的/不懂的</span>
</div></div>
''';
    final detail = parseForumDetail(html, forumId: 38);
    expect(detail.title, '《香格里拉》');
    expect(detail.followCount, 11549);
    expect(detail.postCount, 735);
    expect(detail.viewCount, 425381);
    expect(detail.refinementCount, 13);
    expect(detail.followed, isTrue);
    expect(detail.shareUrl, 'https://masi.ro/f38');
    expect(detail.csrfToken, 'token-1');
    expect(detail.pinnedPosts.single.id, 27766);
    expect(detail.pinnedPosts.single.title, contains('新來的'));
  });

  test('论坛详情解析发帖入口', () {
    const html = '''
<div class="forum-title">《香格里拉》</div>
<a href="/admin/newPost?forum_id=38">发帖</a>
''';
    final detail = parseForumDetail(html, forumId: 38);
    expect(detail.postCreateUrl, contains('/admin/newPost?forum_id=38'));
  });

  test('论坛详情缺少发帖入口时回退论坛网页', () {
    const html = '<div class="forum-title">《香格里拉》</div>';
    final detail = parseForumDetail(html, forumId: 38);
    expect(detail.postCreateUrl, 'https://masiro.me/admin/forum?forum_id=38');
  });

  test('loadMorePost JSON 解析', () {
    final posts = parseForumPostsJson(
      {
        'html': [
          {
            'id': 27766,
            'forum_id': 38,
            'title': '标题',
            'content': '<p>正文</p>',
            'name': '暗羽君',
            'avatar': '/a.webp',
            'level': 6,
            'user_id': 268263,
            'post_time': '2024-01-17 20:17:30',
            'type': 1,
            'refinement': 1,
            'reply_num': 81,
            'count': 16672,
            'thumb_up': 527,
            'cost': 0,
            'top_post': 1,
            'is_liked': 1,
          },
        ],
      },
      forumId: 38,
    );
    expect(posts, hasLength(1));
    expect(posts.single.id, 27766);
    expect(posts.single.refinement, isTrue);
    expect(posts.single.topPost, isTrue);
    expect(posts.single.authorLevel, 6);
    expect(posts.single.replyCount, 81);
    expect(posts.single.liked, isTrue);
    expect(posts.single.createdAt!.year, 2024);
  });

  test('帖子设置状态解析：消息/等级/付费限制', () {
    const html = '''
<div class="tag-list"><ul>
  <li data-id="31719" class="close_notice">关闭消息</li>
  <li data-id="31719" class="open_notice" style="display: none;">打开消息</li>
  <li data-id="31719" class="limit_lv">限制等级</li>
  <li data-id="31719" class="unlimit_lv" style="display: none;">解除限制</li>
  <li data-id="31719" class="cost">付费限制</li>
  <li data-id="31719" class="uncost" style="display: none;">解除付费</li>
</ul></div>
<div class="u-comment top-comment" data-id="31719" data-uid="1" data-name="作者" data-time-str="2026-12-25 08:26:50">
  <h4 class="top-title">标题</h4>
  <div class="u-comment-content"><p>正文</p></div>
</div>
''';
    final post = parseForumPostDetail(html, postId: 31719);
    expect(post, isNotNull);
    expect(post!.canManage, isTrue);
    expect(post.noticeClosed, isFalse);
    expect(post.levelLimited, isFalse);
    expect(post.costLimited, isFalse);
    expect(post.canSetNotice, isTrue);
    expect(post.canLimitLevel, isTrue);
    expect(post.canLimitCost, isTrue);
    expect(post.canDelete, isFalse);
    expect(post.giveaway, isNull);
  });

  test('没有权限的管理操作不提供', () {
    const html = '''
<div class="tag-list"><ul>
  <li class="close_notice">关闭消息</li>
  <li class="limit_lv" style="display:none">限制等级</li>
  <li class="unlimit_lv" style="display: none;">解除限制</li>
</ul></div>
<input class="cost" type="hidden" value="20">
<div class="u-comment top-comment" data-id="1" data-uid="1">
  <h4 class="top-title">标题</h4>
  <div class="u-comment-content"><p>正文</p></div>
</div>
''';
    final post = parseForumPostDetail(html, postId: 1)!;
    expect(post.canSetNotice, isTrue);
    expect(post.canLimitLevel, isFalse);
    expect(post.canLimitCost, isFalse);
    expect(post.canRate, isFalse);
  });

  test('撒币信息：正文下方的发放情况', () {
    final giveaway = parseForumGiveaway(
      '總金幣:50000G 發放數量:100 每份:500G 獲得 率:100% 剩餘數量:31\n獲得:500G',
    )!;
    expect(giveaway.total, 50000);
    expect(giveaway.count, 100);
    expect(giveaway.each, 500);
    expect(giveaway.rate, 100);
    expect(giveaway.remaining, 31);
    expect(giveaway.won, 500);

    final notWon = parseForumGiveaway(
      '总金币：1,000G发放数量：10每份：100G获得率：2.5%剩余数量：0',
    )!;
    expect(notWon.total, 1000);
    expect(notWon.rate, 2.5);
    expect(notWon.remaining, 0);
    expect(notWon.won, isNull);
    expect(parseForumGiveaway('每份:500G'), isNull);
  });

  test('正文和评论里的撒币文字不算', () {
    String page(String content, String below) => '''
<div class="u-comment top-comment" data-id="1" data-uid="1">
  <h4 class="top-title">标题</h4>
  <div class="u-comment-content"><p>$content</p></div>$below
</div>
<div class="u-comment" data-id="2">总金币:1G 每份:1G</div>
''';
    const text = '总金币:500G 发放数量:5 每份:100G';
    expect(
      parseForumPostDetail(page(text, ''), postId: 1)!.giveaway,
      isNull,
    );
    expect(
      parseForumPostDetail(page('', '<p>$text</p>'), postId: 1)!.giveaway!.each,
      100,
    );
    expect(
      parseForumPostDetail('${page('', '')}<p>$text</p>', postId: 1)!
          .giveaway!
          .total,
      500,
    );
  });

  test('帖子主楼解析', () {
    const html = '''
<meta name="csrf-token" content="token-2">
<input id="forum_id" value="38">
<div class="u-comment top-comment" data-id="27766" data-uid="268263"
  data-name="暗羽君" data-avatar="/avatar.webp" data-time-str="2024-01-17 20:17:30">
  <h4 class="top-title">總之，新來的/不懂的請看這裡</h4>
  <div class="u-comment-content"><p>正文</p><a href="/admin/novelReading?cid=1">链接</a></div>
  <div class="u-thumb-button cancel-thumbs-up" data-count="527"></div>
  <li class="u-create-rating" data-eid="comment-top-27766"></li>
  <li class="uncollect" data-id="27766" style=" display: none; "></li>
  <li class="collect" data-id="27766" style=""></li>
  <input class="share-hide" value="https://masi.ro/p27766">
</div>
''';
    final post = parseForumPostDetail(html, postId: 27766);
    expect(post, isNotNull);
    expect(post!.id, 27766);
    expect(post.forumId, 38);
    expect(post.authorName, '暗羽君');
    expect(post.authorAvatar, '/avatar.webp');
    expect(post.userId, 268263);
    expect(post.likeCount, 527);
    expect(post.contentHtml, contains('链接'));
    expect(post.csrfToken, 'token-2');
    expect(post.liked, isTrue);
    expect(post.collected, isFalse);
    expect(post.canRate, isTrue);
    expect(post.shareUrl, 'https://masi.ro/p27766');
  });

  test('没有单独标题的帖子用正文兜底而不是解析失败', () {
    const html = '''
<div class="u-comment top-comment" data-id="27553" data-uid="1"
  data-name="作者" data-avatar="/a.webp" data-time-str="2023-12-26 14:35">
  <div class="u-comment-content"><p>本版小说需要等级多少？</p></div>
  <div class="u-thumb-button do-thumbs-up" data-count="65" data-id="27553" data-type="3"></div>
</div>
''';
    final post = parseForumPostDetail(html, postId: 27553);
    expect(post, isNotNull);
    expect(post!.title, '本版小说需要等级多少？');
    expect(post.likeCount, 65);
  });

  test('论坛评论响应兼容缺少 novel_id/chapter_id 的字段', () {
    final response = PagedCommentResponse.fromJson({
      'total': 81,
      'comments': [
        {
          'id': 1662338,
          'forum_id': 38,
          'post_id': 27766,
          'user_id': 311220,
          'parent_id': 0,
          'type': 1,
          'ban': 0,
          'content': '<p>评论</p>',
          'top_id': 0,
          'reply_user': 268263,
          'created_at': '2024-01-17 21:35:42',
          'floor': 1,
          'thumb_up': 125,
          'hot_comment': 1,
          'name': '文文的猫',
          'avatar': '/a.webp',
          'badges': '',
        },
      ],
      'replys': [],
      'rating': [],
    });
    expect(response.total, 81);
    expect(response.code, 1);
    expect(response.comments.single.novelId, 0);
    expect(response.comments.single.forumId, 38);
    expect(response.comments.single.postId, 27766);
  });

  test('论坛帖子点赞路径：目标已赞走 doThumbUp，目标未赞走 cancelThumbUp', () {
    expect(forumPostThumbUpPath(like: true), 'admin/doThumbUp');
    expect(forumPostThumbUpPath(like: false), 'admin/cancelThumbUp');
  });

  test('论坛评论 read 参数映射：全部为 1，只看楼主为 2', () {
    expect(postCommentReadParam(onlyAuthor: false), 1);
    expect(postCommentReadParam(onlyAuthor: true), 2);
  });

  test('付费帖没有主楼时解析为付费墙', () {
    const html = '''
<div class="error-box">
  <div class="hint">
    <p>名称：<a href="/admin/post?post_id=16299">想问下怎么样才能设定进帖的费用？</a></p>
    <p>有2%概率获得50金币，剩余1份</p>
  </div>
  <img src="/images/打钱.png">
  <p class="hint-btn pay">立即打钱</p>
</div>
<input class="cost" type="hidden" value="20">
<input class="type" type="hidden" value="4">
<input class="object_id" type="hidden" value="16299">
<input class="csrf" type="hidden" value="token">
''';
    final access = parseForumPostAccess(html, postId: 16299);
    expect(access, isNotNull);
    expect(access!.detail, isNull);
    final paywall = access.paywall!;
    expect(paywall.postId, 16299);
    expect(paywall.title, '想问下怎么样才能设定进帖的费用？');
    expect(paywall.cost, 20);
    expect(paywall.type, 4);
    expect(paywall.objectId, 16299);
    expect(paywall.csrfToken, 'token');
    expect(paywall.hint, contains('剩余1份'));
  });

  test('论坛/帖子链接识别', () {
    expect(forumIdFromUrl('/admin/forum?forum_id=38'), 38);
    expect(forumIdFromUrl('https://masi.ro/f38'), 38);
    expect(postIdFromUrl('/admin/post?post_id=27766&page=1'), 27766);
  });
}

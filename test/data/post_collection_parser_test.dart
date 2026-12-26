import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/post_collection_parser.dart';

void main() {
  test('解析论坛收藏两个子标签：论坛和帖子', () {
    const html = '''
<div class="layui-tab-content">
  <div class="layui-tab-item layui-show">
    <div class="forum-box">
      <ul class="forum-left-list">
        <a href="https://masiro.me/admin/forum?forum_id=38">
          <li class="forum-li" data-id="38">
            <img class="logo-img" src="/images/encode/cover.webp?quality=20">
            香格里拉
          </li>
        </a>
      </ul>
      <ul class="forum-right-list">
        <li class="add-to-homepage">
          <img class="logo-img" src="https://masiro.me/masiroImg/novel-default.jpg?quality=20">
          将论坛收藏添加到首页
        </li>
      </ul>
    </div>
  </div>
  <div class="layui-tab-item">
    <div class="post-box">
      <div class="post-header">
        <div class="head-pic-box"><img class="head-pic" src="/head.webp"></div>
        <div class="head-info-box">
          <span class="user-name">泠月999</span>
          <span class="user-lev">lv2</span>
          <br>
          <span class="time" title="10-22 15:07:09">2月前</span>
        </div>
      </div>
      <div class="post-body" data-cost="0" data-pid="31582" data-uid="445739">
        <span class="post-tag">杂谈</span>
        <span class="post-content">
          <b>快升级吧</b>
          <br>
          <span class="content-text"><p>我想看书啊</p></span>
        </span>
      </div>
      <div class="post-footer">
        <i class="fa fa-comment-o">评论(13)</i>
        <i class="fa fa-book">阅
读(94)</i>
      </div>
    </div>
  </div>
</div>
''';
    final data = parsePostCollection(html);
    expect(data.forums, hasLength(1));
    expect(data.forums.single.id, 38);
    expect(data.forums.single.title, '香格里拉');
    expect(data.forums.single.coverUrl, startsWith('/images/encode/cover.webp'));
    expect(data.posts, hasLength(1));
    final post = data.posts.single;
    expect(post.id, 31582);
    expect(post.userId, 445739);
    expect(post.authorName, '泠月999');
    expect(post.authorLevel, 2);
    expect(post.timeText, '2月前');
    expect(post.tag, '杂谈');
    expect(post.title, '快升级吧');
    expect(post.contentHtml, '<p>我想看书啊</p>');
    expect(post.replyCount, 13);
    expect(post.viewCount, 94);
  });

  test('论坛收藏兼容空论坛/空帖子', () {
    final data = parsePostCollection('<div class="forum-box"></div><div class="post-box"></div>');
    expect(data.forums, isEmpty);
    expect(data.posts, isEmpty);
  });
}

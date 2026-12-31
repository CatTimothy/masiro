import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/masiro_link_target.dart';
import 'package:masiro/misc/router.dart';

void main() {
  test('站点根链接和 /admin 进原生首页', () {
    expect(masiroLinkTargetFromUrl('https://masiro.me')?.location, RoutePath.home);
    expect(
      masiroLinkTargetFromUrl('https://masiro.me/admin?_=1')?.location,
      RoutePath.home,
    );
    expect(
      masiroLinkTargetFromUrl('https://masiro.moe/')?.location,
      RoutePath.home,
    );
  });

  test('短链和它跳转后的地址都进原生页面', () {
    for (final prefix in ['https://masi.ro', 'https://masiro.me/shareLinks']) {
      final novel = masiroLinkTargetFromUrl('$prefix/n34');
      expect(novel?.location, RoutePath.novel);
      expect(novel?.extra?['novelId'], 34);
      expect(
        masiroLinkTargetFromUrl('$prefix/p9')?.location,
        RoutePath.forumPost,
      );
      expect(chapterIdFromUrl('$prefix/c2529'), 2529);
    }
  });

  test('个人主页、论坛和消息中心进原生页面', () {
    expect(
      masiroLinkTargetFromUrl(
        'https://masiro.me/admin/userCenterShow?user_id=155185',
      )?.location,
      '${RoutePath.userCenter}?user_id=155185',
    );
    expect(
      masiroLinkTargetFromUrl('https://masiro.me/admin/forum')?.location,
      RoutePath.forum,
    );
    final forum = masiroLinkTargetFromUrl(
      'https://masiro.me/admin/forum?forum_id=38',
    );
    expect(forum?.location, RoutePath.forumDetail);
    expect(forum?.extra?['forumId'], 38);
    final notices = masiroLinkTargetFromUrl(
      'https://masiro.me/admin/noticeCenter?is_sys=1',
    );
    expect(notices?.location, RoutePath.notices);
    expect(notices?.extra?['initialTab'], 'system');
  });

  test('我的申请、物品、样式、拍卖进原生页面', () {
    expect(
      masiroLinkTargetFromUrl('https://masiro.me/admin/authApply')?.location,
      RoutePath.authApply,
    );
    expect(
      masiroLinkTargetFromUrl('https://masiro.me/admin/novelApply')?.location,
      RoutePath.novelApply,
    );
    expect(
      masiroLinkTargetFromUrl('https://masiro.me/admin/forumApply')?.location,
      RoutePath.forumApply,
    );
    expect(
      masiroLinkTargetFromUrl('https://masiro.me/admin/unsealApply')?.location,
      RoutePath.unsealApply,
    );
    expect(
      masiroLinkTargetFromUrl('https://masiro.me/admin/tipOff')?.location,
      RoutePath.myReports,
    );
    expect(
      masiroLinkTargetFromUrl('https://masiro.me/admin/myItemBox')?.location,
      RoutePath.myItems,
    );
    expect(
      masiroLinkTargetFromUrl('https://masiro.me/admin/myStyle')?.location,
      RoutePath.myStyles,
    );
    expect(
      masiroLinkTargetFromUrl('https://masiro.me/admin/shop')?.location,
      RoutePath.itemAuction,
    );
    expect(
      masiroLinkTargetFromUrl('https://masiro.me/admin/styleShop')?.location,
      RoutePath.styleAuction,
    );
  });

  test('短链 n/f/p 进原生作品、论坛、帖子页', () {
    final novel = masiroLinkTargetFromUrl('https://masi.ro/n1325');
    expect(novel?.location, RoutePath.novel);
    expect(novel?.extra?['novelId'], 1325);
    final forum = masiroLinkTargetFromUrl('https://masi.ro/f38/');
    expect(forum?.location, RoutePath.forumDetail);
    expect(forum?.extra?['forumId'], 38);
    final post = masiroLinkTargetFromUrl('https://masi.ro/p21339');
    expect(post?.location, RoutePath.forumPost);
    expect(post?.extra?['postId'], 21339);
    expect(masiroLinkTargetFromUrl('https://example.com/n1325'), isNull);
  });

  test('未知站内页返回 null，由调用方回落', () {
    expect(
      masiroLinkTargetFromUrl('https://masiro.me/admin/someUnknownPage'),
      isNull,
    );
  });
}

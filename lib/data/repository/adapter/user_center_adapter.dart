import 'package:html/parser.dart' as html_parser;
import 'package:masiro/data/network/response/user_center_response.dart';
import 'package:masiro/data/repository/model/user_center.dart';

UserCenterProfile userCenterResponseToProfile(UserCenterResponse r) {
  return UserCenterProfile(
    id: r.id,
    myId: r.myId,
    name: r.name,
    level: r.level,
    avatar: r.avatar,
    coinCount: r.coinCount,
    expText: r.expText,
    fanCount: r.fanCount,
    postCount: r.postCount,
    days: r.days,
    csrfToken: r.csrfToken,
    isFollowing: r.isFollowing,
    badges: r.badges
        .map((badge) => UserCenterBadge(id: badge.id, hidden: badge.hidden))
        .toList(),
    badgeScriptUrl: r.badgeScriptUrl,
  );
}

UserSettings userSettingsResponseToSettings(UserSettingsResponse r) {
  return UserSettings(
    username: r.username,
    name: r.name,
    avatar: r.avatar,
    csrfToken: r.csrfToken,
    previousUrl: r.previousUrl,
  );
}

List<UserCenterUser> userCenterUsersResponseToList(
  List<UserCenterUserResponse> responses,
) {
  return responses
      .where((user) => user.id > 0)
      .map(
        (user) => UserCenterUser(
          id: user.id,
          name: user.name,
          avatar: user.avatar,
        ),
      )
      .toList();
}

UserCenterBooks userCenterBooksResponseToModel(
  UserCenterBooksResponse response,
) {
  return UserCenterBooks(
    translated: response.translated
        .map(
          (book) => UserCenterBook(
            id: book.id,
            title: book.title,
            original: book.original,
          ),
        )
        .toList(),
    original: response.original
        .map(
          (book) => UserCenterBook(
            id: book.id,
            title: book.title,
            original: book.original,
          ),
        )
        .toList(),
  );
}

UserCenterPostsPage userPostPageResponseToModel(UserPostPageResponse r) {
  return UserCenterPostsPage(
    posts: r.posts
        .map(
          (post) => UserCenterPost(
            id: post.id,
            userId: post.userId,
            userName: post.userName,
            avatar: post.avatar,
            level: post.level,
            type: post.type,
            title: post.title,
            content: post.content,
            plainText: _plainText(post.content),
            postTime: post.postTime,
            cost: post.cost,
            replyCount: post.replyCount,
            viewCount: post.viewCount,
            refinement: post.refinement,
          ),
        )
        .toList(),
    page: r.page,
    noMore: r.noMore,
    msg: r.msg,
    ok: r.ok,
  );
}

String _plainText(String html) {
  if (html.isEmpty) {
    return '';
  }
  return html_parser
      .parseFragment(html)
      .text
      ?.replaceAll(RegExp(r'\s+'), ' ')
      .trim() ??
      '';
}

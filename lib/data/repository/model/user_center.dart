import 'package:equatable/equatable.dart';

/// 个人主页里的徽章（id + 是否被隐藏）。
class UserCenterBadge extends Equatable {
  final int id;
  final bool hidden;

  const UserCenterBadge({required this.id, required this.hidden});

  @override
  List<Object?> get props => [id, hidden];
}

/// 徽章定义（来自站点静态 user-badge.js）。
class UserCenterBadgeDefinition extends Equatable {
  final int id;
  final String name;
  final String texture;
  final String baseColor;

  const UserCenterBadgeDefinition({
    required this.id,
    required this.name,
    required this.texture,
    required this.baseColor,
  });

  @override
  List<Object?> get props => [id, name, texture, baseColor];
}

/// 个人主页头部信息。
class UserCenterProfile extends Equatable {
  final int id;
  final int myId;
  final String name;
  final int level;
  final String avatar;
  final int coinCount;
  final String expText;
  final int fanCount;
  final int postCount;
  final int days;
  final String csrfToken;
  final bool isFollowing;
  final List<UserCenterBadge> badges;
  final String badgeScriptUrl;

  const UserCenterProfile({
    required this.id,
    required this.myId,
    required this.name,
    required this.level,
    required this.avatar,
    required this.coinCount,
    required this.expText,
    required this.fanCount,
    required this.postCount,
    required this.days,
    required this.csrfToken,
    required this.isFollowing,
    required this.badges,
    required this.badgeScriptUrl,
  });

  bool get isSelf => myId != 0 && myId == id;

  UserCenterProfile copyWith({
    int? fanCount,
    bool? isFollowing,
  }) {
    return UserCenterProfile(
      id: id,
      myId: myId,
      name: name,
      level: level,
      avatar: avatar,
      coinCount: coinCount,
      expText: expText,
      fanCount: fanCount ?? this.fanCount,
      postCount: postCount,
      days: days,
      csrfToken: csrfToken,
      isFollowing: isFollowing ?? this.isFollowing,
      badges: badges,
      badgeScriptUrl: badgeScriptUrl,
    );
  }

  @override
  List<Object?> get props => [
        id,
        myId,
        name,
        level,
        avatar,
        coinCount,
        expText,
        fanCount,
        postCount,
        days,
        csrfToken,
        isFollowing,
        badges,
        badgeScriptUrl,
      ];
}

/// 个人资料里可修改的部分（站点目前只有头像）。
class UserSettings extends Equatable {
  final String username;
  final String name;
  final String avatar;
  final String csrfToken;
  final String previousUrl;

  const UserSettings({
    required this.username,
    required this.name,
    required this.avatar,
    required this.csrfToken,
    required this.previousUrl,
  });

  @override
  List<Object?> get props => [username, name, avatar, csrfToken, previousUrl];
}

class UserCenterUser extends Equatable {
  final int id;
  final String name;
  final String avatar;

  const UserCenterUser({
    required this.id,
    required this.name,
    required this.avatar,
  });

  @override
  List<Object?> get props => [id, name, avatar];
}

class UserCenterBook extends Equatable {
  final int id;
  final String title;
  final bool original;

  const UserCenterBook({
    required this.id,
    required this.title,
    required this.original,
  });

  @override
  List<Object?> get props => [id, title, original];
}

class UserCenterPost extends Equatable {
  final int id;
  final int userId;
  final String userName;
  final String avatar;
  final int level;
  final int type;
  final String title;
  final String content;
  final String plainText;
  final DateTime? postTime;
  final int cost;
  final int replyCount;
  final int viewCount;
  final bool refinement;

  const UserCenterPost({
    required this.id,
    required this.userId,
    required this.userName,
    required this.avatar,
    required this.level,
    required this.type,
    required this.title,
    required this.content,
    required this.plainText,
    required this.postTime,
    required this.cost,
    required this.replyCount,
    required this.viewCount,
    required this.refinement,
  });

  @override
  List<Object?> get props => [
        id,
        userId,
        userName,
        avatar,
        level,
        type,
        title,
        content,
        plainText,
        postTime,
        cost,
        replyCount,
        viewCount,
        refinement,
      ];
}

class UserCenterPostsPage extends Equatable {
  final List<UserCenterPost> posts;
  final int page;
  final bool noMore;
  final String? msg;
  final bool ok;

  const UserCenterPostsPage({
    required this.posts,
    required this.page,
    required this.noMore,
    required this.msg,
    required this.ok,
  });

  @override
  List<Object?> get props => [posts, page, noMore, msg, ok];
}

class UserCenterBooks extends Equatable {
  final List<UserCenterBook> translated;
  final List<UserCenterBook> original;

  const UserCenterBooks({
    required this.translated,
    required this.original,
  });

  bool get isEmpty => translated.isEmpty && original.isEmpty;

  @override
  List<Object?> get props => [translated, original];
}

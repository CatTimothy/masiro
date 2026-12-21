import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

/// 个人主页 HTML 里的资料头和 CSRF token。
class UserCenterBadgeResponse {
  final int id;
  final bool hidden;

  const UserCenterBadgeResponse({required this.id, required this.hidden});
}

class UserCenterResponse {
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
  final List<UserCenterBadgeResponse> badges;
  final String badgeScriptUrl;

  const UserCenterResponse({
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

  factory UserCenterResponse.fromHtml(String html) {
    final document = html_parser.parse(html);
    final body =
        document.querySelector('.forum-head-box') ?? document.body;
    final id = _inputInt(document, '#user_id') ??
        _firstInt(document.querySelector('.middle-area')?.text, r'ID\s*[:：]\s*(\d+)') ??
        0;
    final myId = _inputInt(document, '#my_id') ?? 0;
    final name =
        body?.querySelector('.user-name-info')?.text.trim() ??
        body?.querySelector('.user-name-info')?.attributes['data-text']?.trim() ??
        '';
    final level =
        _firstInt(body?.querySelector('.user-name-box .user-lev')?.text, r'(\d+)') ??
        0;
    final avatar =
        body?.querySelector('.avatar-box img.avatar')?.attributes['src']?.trim() ??
        '';
    final middleText = body?.querySelector('.middle-area')?.text ?? '';
    final fanText = body?.querySelector('.fans')?.text ?? '';
    final expText = _expText(body?.querySelector('.exp')?.text.trim() ?? '-');
    final csrfToken =
        document.querySelector('input#csrf')?.attributes['value'] ?? '';
    final isFollowing =
        body?.querySelector('.footer-area .unfollow-user') != null;
    final badges = _parseBadges(
      document.querySelector('#badge-json')?.text ?? '',
    );
    final badgeScriptUrl = document
            .querySelector('script[src*="user-badge.js"]')
            ?.attributes['src']
            ?.trim() ??
        '';

    return UserCenterResponse(
      id: id,
      myId: myId,
      name: name,
      level: level,
      avatar: avatar,
      coinCount: _firstInt(middleText, r'金币\s*[:：]\s*(\d+)') ?? 0,
      expText: expText,
      fanCount: int.tryParse(fanText.trim()) ?? 0,
      postCount: _firstInt(middleText, r'帖子\s*[:：]\s*(\d+)') ?? 0,
      days: _firstInt(middleText, r'资历\s*[:：]\s*(\d+)\s*天') ?? 0,
      csrfToken: csrfToken,
      isFollowing: isFollowing,
      badges: badges,
      badgeScriptUrl: badgeScriptUrl,
    );
  }

  static List<UserCenterBadgeResponse> _parseBadges(String raw) {
    final result = <UserCenterBadgeResponse>[];
    if (raw.trim().isEmpty) {
      return result;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return result;
      }
      for (final item in decoded) {
        if (item is! Map) {
          continue;
        }
        final id = _asInt(item['badge_id'] ?? item['id']) ?? 0;
        if (id <= 0) {
          continue;
        }
        final hiddenValue = item['hide'];
        final hidden = hiddenValue is bool
            ? hiddenValue
            : hiddenValue is num
                ? hiddenValue != 0
                : hiddenValue?.toString() == '1';
        result.add(UserCenterBadgeResponse(id: id, hidden: hidden));
      }
    } catch (_) {
      // 徽章 JSON 损坏时忽略，不影响主页其他内容。
    }
    return result;
  }

  static int? _inputInt(dom.Document document, String selector) {
    final raw = document.querySelector(selector)?.attributes['value'];
    return int.tryParse(raw ?? '');
  }

  static String _expText(String raw) {
    if (raw.isEmpty || raw.contains('/')) {
      return raw.isEmpty ? '-' : raw;
    }
    final exp = int.tryParse(raw);
    if (exp == null) {
      return raw;
    }
    final suffix = exp >= 9000
        ? '/∞'
        : exp >= 2000
            ? '/9000'
            : exp >= 700
                ? '/2000'
                : exp >= 150
                    ? '/700'
                    : exp >= 50
                        ? '/150'
                        : exp >= 10
                            ? '/50'
                            : exp >= -10
                                ? '/10'
                                : exp >= -50
                                    ? '/-10'
                                    : exp >= -150
                                        ? '/-50'
                                        : exp >= -700
                                            ? '/-150'
                                            : exp >= -2000
                                                ? '/-700'
                                                : exp >= -9000
                                                    ? '/-2000'
                                                    : '/-9000';
    return '$exp$suffix';
  }

  static int? _firstInt(String? text, String pattern) {
    if (text == null || text.isEmpty) {
      return null;
    }
    final match = RegExp(pattern).firstMatch(text);
    return match == null ? null : int.tryParse(match.group(1) ?? '');
  }

  static int? _asInt(dynamic value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    if (value is String) {
      return int.tryParse(value.trim());
    }
    return null;
  }
}

/// 设置页（/admin/auth/setting）的资料。用户名、名称在站点里是只读的，
/// 只有头像通过头像裁剪接口修改。
class UserSettingsResponse {
  final String username;
  final String name;
  final String avatar;
  final String csrfToken;
  final String previousUrl;

  const UserSettingsResponse({
    required this.username,
    required this.name,
    required this.avatar,
    required this.csrfToken,
    required this.previousUrl,
  });

  factory UserSettingsResponse.fromHtml(String html) {
    final document = html_parser.parse(html);
    final form = document.querySelector('form[action="/admin/auth/setting"]');
    if (form == null) {
      throw StateError('无法解析用户设置页');
    }

    final avatar =
        form.querySelector('input[name="avatar"]')?.attributes['value'] ?? '';
    final token =
        form.querySelector('input[name="_token"]')?.attributes['value'] ?? '';
    final previous =
        form.querySelector('input[name="_previous_"]')?.attributes['value'] ?? '';
    final username = _boxValue(form, '用户名');
    final name = _boxValue(form, '名称');
    return UserSettingsResponse(
      username: username,
      name: name,
      avatar: avatar,
      csrfToken: token,
      previousUrl: previous,
    );
  }

  static String _boxValue(dom.Element form, String labelText) {
    for (final group in form.querySelectorAll('.form-group')) {
      final label = group.querySelector('label')?.text.trim();
      if (label == labelText) {
        return group.querySelector('.box-body')?.text.trim() ??
            group.querySelector('input')?.attributes['value'] ??
            '';
      }
    }
    return '';
  }
}

/// 关注/粉丝列表里的一个用户。
class UserCenterUserResponse {
  final int id;
  final String name;
  final String avatar;

  const UserCenterUserResponse({
    required this.id,
    required this.name,
    required this.avatar,
  });

  factory UserCenterUserResponse.fromJson(Map<String, dynamic> json) {
    return UserCenterUserResponse(
      id: _asInt(json['id']) ?? 0,
      name: '${json['name'] ?? ''}'.trim(),
      avatar: '${json['avatar'] ?? ''}'.trim(),
    );
  }
}

/// 资历里的翻译小说/原创小说。
class UserCenterBookResponse {
  final int id;
  final String title;
  final bool original;

  const UserCenterBookResponse({
    required this.id,
    required this.title,
    required this.original,
  });

  factory UserCenterBookResponse.fromJson(
    Map<String, dynamic> json, {
    required bool original,
  }) {
    return UserCenterBookResponse(
      id: _asInt(json['id']) ?? 0,
      title: '${json['title'] ?? ''}'.trim(),
      original: original,
    );
  }
}

class UserCenterBooksResponse {
  final List<UserCenterBookResponse> translated;
  final List<UserCenterBookResponse> original;

  const UserCenterBooksResponse({
    required this.translated,
    required this.original,
  });

  factory UserCenterBooksResponse.fromJson(Map<String, dynamic> json) {
    final res = json['res'];
    if (res is! Map) {
      return const UserCenterBooksResponse(translated: [], original: []);
    }
    final translated = _books(res['fy_books'], original: false);
    final original = _books(res['yc_books'], original: true);
    return UserCenterBooksResponse(
      translated: translated,
      original: original,
    );
  }

  static List<UserCenterBookResponse> _books(
    dynamic value, {
    required bool original,
  }) {
    if (value is! List) {
      return const [];
    }
    return value
        .whereType<Map>()
        .map(
          (item) => UserCenterBookResponse.fromJson(
            Map<String, dynamic>.from(item),
            original: original,
          ),
        )
        .where((book) => book.id > 0)
        .toList();
  }
}

class UserPostPageResponse {
  final List<UserPostResponse> posts;
  final int page;
  final bool noMore;
  final String? msg;
  final bool ok;

  const UserPostPageResponse({
    required this.posts,
    required this.page,
    required this.noMore,
    required this.msg,
    required this.ok,
  });

  factory UserPostPageResponse.fromJson(Map<String, dynamic> json) {
    final code = json['code'];
    final ok = code == 1 || code == '1';
    final rawPosts = json['posts'];
    final posts = <UserPostResponse>[];
    if (rawPosts is List) {
      for (final item in rawPosts) {
        if (item is Map) {
          posts.add(
            UserPostResponse.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    return UserPostPageResponse(
      posts: posts,
      page: _asInt(json['page']) ?? 1,
      noMore: json['noMore'] == true,
      msg: json['msg']?.toString(),
      ok: ok,
    );
  }
}

class UserPostResponse {
  final int id;
  final int userId;
  final String userName;
  final String avatar;
  final int level;
  final int type;
  final String title;
  final String content;
  final DateTime? postTime;
  final int cost;
  final int replyCount;
  final int viewCount;
  final bool refinement;

  const UserPostResponse({
    required this.id,
    required this.userId,
    required this.userName,
    required this.avatar,
    required this.level,
    required this.type,
    required this.title,
    required this.content,
    required this.postTime,
    required this.cost,
    required this.replyCount,
    required this.viewCount,
    required this.refinement,
  });

  factory UserPostResponse.fromJson(Map<String, dynamic> json) {
    return UserPostResponse(
      id: _asInt(json['id']) ?? 0,
      userId: _asInt(json['user_id']) ?? 0,
      userName: '${json['name'] ?? ''}'.trim(),
      avatar: '${json['avatar'] ?? ''}'.trim(),
      level: _asInt(json['level']) ?? 0,
      type: _asInt(json['type']) ?? 0,
      title: '${json['title'] ?? ''}'.trim(),
      content: '${json['content'] ?? ''}',
      postTime: _parseDateTime(json['post_time'] ?? json['created_at']),
      cost: _asInt(json['cost']) ?? 0,
      replyCount: _asInt(json['reply_num']) ?? 0,
      viewCount: _asInt(json['count']) ?? 0,
      refinement: json['refinement'] == true || _asInt(json['refinement']) == 1,
    );
  }
}

int? _asInt(dynamic value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value.trim());
  }
  return null;
}

DateTime? _parseDateTime(dynamic value) {
  if (value == null) {
    return null;
  }
  if (value is num) {
    final number = value.toInt();
    return DateTime.fromMillisecondsSinceEpoch(
      number > 1000000000000 ? number : number * 1000,
    );
  }
  final text = '$value'.trim();
  if (text.isEmpty) {
    return null;
  }
  final number = int.tryParse(text);
  if (number != null) {
    return DateTime.fromMillisecondsSinceEpoch(
      number > 1000000000000 ? number : number * 1000,
    );
  }
  return DateTime.tryParse(text.replaceFirst(' ', 'T'));
}

/// 供页面解析或调试时使用的 JSON 解码辅助。
Map<String, dynamic>? tryDecodeJsonObject(String text) {
  try {
    final decoded = jsonDecode(text);
    if (decoded is Map) {
      return Map<String, dynamic>.from(decoded);
    }
  } catch (_) {
    // 不是 JSON，交给调用方处理。
  }
  return null;
}

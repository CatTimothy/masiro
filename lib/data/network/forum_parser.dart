import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

/// 首页/论坛列表里的一个论坛。
class ForumListItem {
  const ForumListItem({
    required this.id,
    required this.title,
    required this.brief,
    required this.coverUrl,
  });

  final int id;
  final String title;
  final String brief;
  final String coverUrl;

  factory ForumListItem.fromCacheJson(Map<String, dynamic> json) {
    return ForumListItem(
      id: _int(json['id']) ?? 0,
      title: '${json['title'] ?? ''}',
      brief: '${json['brief'] ?? ''}',
      coverUrl: '${json['coverUrl'] ?? ''}',
    );
  }

  Map<String, Object?> toCacheJson() => <String, Object?>{
        'id': id,
        'title': title,
        'brief': brief,
        'coverUrl': coverUrl,
      };
}

/// 论坛列表页。
class ForumListPage {
  const ForumListPage({
    required this.forums,
    required this.page,
    required this.totalPages,
  });

  final List<ForumListItem> forums;
  final int page;
  final int totalPages;

  factory ForumListPage.fromCacheJson(Map<String, dynamic> json) {
    final raw = json['forums'];
    return ForumListPage(
      forums: <ForumListItem>[
        if (raw is List)
          for (final value in raw)
            if (value is Map)
              ForumListItem.fromCacheJson(Map<String, dynamic>.from(value)),
      ],
      page: _int(json['page']) ?? 1,
      totalPages: _int(json['totalPages']) ?? 1,
    );
  }

  Map<String, Object?> toCacheJson() => <String, Object?>{
        'forums': [for (final forum in forums) forum.toCacheJson()],
        'page': page,
        'totalPages': totalPages,
      };
}

/// 论坛详情顶部信息。
class ForumDetail {
  const ForumDetail({
    required this.id,
    required this.title,
    required this.coverUrl,
    required this.backgroundUrl,
    required this.followCount,
    required this.postCount,
    required this.viewCount,
    required this.refinementCount,
    required this.followed,
    required this.shareUrl,
    required this.csrfToken,
    required this.pinnedPosts,
    this.postCreateUrl = '',
  });

  final int id;
  final String title;
  final String coverUrl;
  final String backgroundUrl;
  final int followCount;
  final int postCount;
  final int viewCount;
  final int refinementCount;
  final bool followed;
  final String shareUrl;
  final String csrfToken;
  final List<ForumPinnedPost> pinnedPosts;

  /// 站点论坛页的「发帖」入口；拿不到具体新帖地址时回退到论坛网页。
  final String postCreateUrl;
}

class ForumPinnedPost {
  const ForumPinnedPost({required this.id, required this.title});

  final int id;
  final String title;
}

/// 论坛详情里的帖子条目（来自 /admin/loadMorePost 的 JSON）。
class ForumPostItem {
  const ForumPostItem({
    required this.id,
    required this.forumId,
    required this.title,
    required this.contentHtml,
    required this.authorName,
    required this.authorAvatar,
    required this.authorLevel,
    required this.userId,
    required this.createdAt,
    required this.type,
    required this.refinement,
    required this.replyCount,
    required this.viewCount,
    required this.thumbUp,
    required this.cost,
    required this.topPost,
    this.liked = false,
  });

  final int id;
  final int forumId;
  final String title;
  final String contentHtml;
  final String authorName;
  final String authorAvatar;
  final int authorLevel;
  final int userId;
  final DateTime? createdAt;
  final int type;
  final bool refinement;
  final int replyCount;
  final int viewCount;
  final int thumbUp;
  final int cost;
  final bool topPost;
  final bool liked;

  ForumPostItem copyWith({int? thumbUp, bool? liked}) {
    return ForumPostItem(
      id: id,
      forumId: forumId,
      title: title,
      contentHtml: contentHtml,
      authorName: authorName,
      authorAvatar: authorAvatar,
      authorLevel: authorLevel,
      userId: userId,
      createdAt: createdAt,
      type: type,
      refinement: refinement,
      replyCount: replyCount,
      viewCount: viewCount,
      thumbUp: thumbUp ?? this.thumbUp,
      cost: cost,
      topPost: topPost,
      liked: liked ?? this.liked,
    );
  }
}

/// 帖子详情主楼。
class ForumPostDetail {
  const ForumPostDetail({
    required this.id,
    required this.forumId,
    required this.title,
    required this.contentHtml,
    required this.authorName,
    required this.authorAvatar,
    required this.userId,
    required this.createdAt,
    required this.likeCount,
    required this.csrfToken,
    this.liked = false,
    this.collected = false,
    this.canRate = false,
    this.shareUrl = '',
    this.canManage = false,
    this.noticeClosed = false,
    this.levelLimited = false,
    this.costLimited = false,
    this.canSetNotice = false,
    this.canLimitLevel = false,
    this.canLimitCost = false,
    this.canDelete = false,
    this.giveaway,
  });

  final int id;
  final int forumId;
  final String title;
  final String contentHtml;
  final String authorName;
  final String authorAvatar;
  final int userId;
  final DateTime? createdAt;
  final int likeCount;
  final String csrfToken;
  final bool liked;
  final bool collected;
  final bool canRate;
  final String shareUrl;

  /// 当前账号可管理本帖（编辑/设置/删除）。
  final bool canManage;
  final bool noticeClosed;
  final bool levelLimited;
  final bool costLimited;

  /// 站点页面上实际提供的管理操作；没有权限的不显示。
  final bool canSetNotice;
  final bool canLimitLevel;
  final bool canLimitCost;
  final bool canDelete;

  /// 撒币帖的发放情况；普通帖子为空。
  final ForumGiveaway? giveaway;

  ForumPostDetail copyWith({
    int? likeCount,
    bool? liked,
    bool? collected,
  }) {
    return ForumPostDetail(
      id: id,
      forumId: forumId,
      title: title,
      contentHtml: contentHtml,
      authorName: authorName,
      authorAvatar: authorAvatar,
      userId: userId,
      createdAt: createdAt,
      likeCount: likeCount ?? this.likeCount,
      csrfToken: csrfToken,
      liked: liked ?? this.liked,
      collected: collected ?? this.collected,
      canRate: canRate,
      shareUrl: shareUrl,
      canManage: canManage,
      noticeClosed: noticeClosed,
      levelLimited: levelLimited,
      costLimited: costLimited,
      canSetNotice: canSetNotice,
      canLimitLevel: canLimitLevel,
      canLimitCost: canLimitCost,
      canDelete: canDelete,
      giveaway: giveaway,
    );
  }
}

/// 撒币帖的发放情况。站点没给的项目为空。
class ForumGiveaway {
  const ForumGiveaway({
    this.total,
    this.count,
    this.each,
    this.rate,
    this.remaining,
    this.won,
  });

  /// 总金币。
  final int? total;

  /// 发放份数。
  final int? count;

  /// 每份金币。
  final int? each;

  /// 获得率（百分比）。
  final num? rate;

  /// 剩余份数。
  final int? remaining;

  /// 当前账号获得的金币。
  final int? won;
}

/// 从页面文字里识别撒币信息，简体、繁体都支持。
///
/// 只按文字标签匹配，不依赖站点的 class；至少认出两项才算撒币帖。
ForumGiveaway? parseForumGiveaway(String text) {
  final compact = text.replaceAll(RegExp(r'\s+'), '');
  num? read(String label) {
    final match = RegExp('(?:$label)[:：]([0-9][0-9,]*(?:\\.[0-9]+)?)')
        .firstMatch(compact);
    return match == null ? null : num.tryParse(match[1]!.replaceAll(',', ''));
  }

  final giveaway = ForumGiveaway(
    total: read('总金币|總金幣')?.toInt(),
    count: read('发放数量|發放數量')?.toInt(),
    each: read('每份')?.toInt(),
    rate: read('获得率|獲得率'),
    remaining: read('剩余数量|剩餘數量')?.toInt(),
    won: read('获得|獲得')?.toInt(),
  );
  final found = [
    giveaway.total,
    giveaway.count,
    giveaway.each,
    giveaway.remaining,
  ].nonNulls.length;
  return found >= 2 ? giveaway : null;
}

/// 付费帖的支付页数据。
class ForumPostPaywall {
  const ForumPostPaywall({
    required this.postId,
    required this.title,
    required this.cost,
    required this.type,
    required this.objectId,
    required this.csrfToken,
    this.hint = '',
  });

  final int postId;
  final String title;
  final int cost;
  final int type;
  final int objectId;
  final String csrfToken;
  final String hint;
}

/// 帖子页解析结果：正常帖子或付费墙。
class ForumPostAccess {
  const ForumPostAccess({this.detail, this.paywall});

  final ForumPostDetail? detail;
  final ForumPostPaywall? paywall;
}

/// 解析 `/admin/forumList?type=2...`。
ForumListPage parseForumListPage(String html, {int page = 1}) {
  final document = html_parser.parse(html);
  final forums = <ForumListItem>[];
  for (final box in document.querySelectorAll('.forum-box')) {
    final id = _int(box.attributes['data-id']);
    if (id == null || id <= 0) {
      continue;
    }
    final title = _clean(_text(box.querySelector('.f-name')));
    if (title.isEmpty) {
      continue;
    }
    forums.add(
      ForumListItem(
        id: id,
        title: title,
        brief: _clean(_text(box.querySelector('.f-brief'))),
        coverUrl: _attr(box.querySelector('.f-logo'), 'src'),
      ),
    );
  }
  var totalPages = page < 1 ? 1 : page;
  for (final link in document.querySelectorAll('.pagination .page-link')) {
    final href = link.attributes['href'];
    final uri = href == null ? null : Uri.tryParse(href);
    final linkPage = _int(uri?.queryParameters['page']);
    if (linkPage != null && linkPage > totalPages) {
      totalPages = linkPage;
    }
  }
  return ForumListPage(forums: forums, page: page, totalPages: totalPages);
}

/// 解析 `/admin/forum?forum_id=38` 的头部信息。
ForumDetail parseForumDetail(String html, {required int forumId}) {
  final document = html_parser.parse(html);
  final follow = document.querySelector('.unfollow-btn');
  final followStyle = (follow?.attributes['style'] ?? '').toLowerCase();
  final followBtn = document.querySelector('.follow-btn');
  final followBtnStyle =
      (followBtn?.attributes['style'] ?? '').toLowerCase();
  final followed = follow != null &&
      !followStyle.contains('display: none') &&
      !followStyle.contains('display:none') &&
      (followBtn == null ||
          followBtnStyle.contains('display: none') ||
          followBtnStyle.contains('display:none'));
  final stats = _clean(_text(document.querySelector('.follow-info')));
  final bgStyle = document.querySelector('.forum-background')?.attributes['style'] ?? '';
  final bgMatch = RegExp(r'url\(([^)]+)\)').firstMatch(bgStyle);
  final pinned = <ForumPinnedPost>[];
  // 站点不同版本可能把发帖入口写成链接或按钮；优先取明确指向发帖的链接。
  String postCreateUrl = '';
  for (final anchor in document.querySelectorAll('a')) {
    final href = _attr(anchor, 'href');
    final text = _clean(_text(anchor));
    if (href.isEmpty ||
        href == '#' ||
        href.toLowerCase().startsWith('javascript:')) {
      continue;
    }
    if (text.contains('发帖') ||
        text.contains('发表新帖') ||
        text.contains('发布新帖')) {
      postCreateUrl = _resolveForumUrl(href, forumId: forumId);
      break;
    }
  }
  if (postCreateUrl.isEmpty) {
    postCreateUrl = 'https://masiro.me/admin/forum?forum_id=$forumId';
  }
  for (final item in document.querySelectorAll('.sticky .top-tips')) {
    final id = _int(item.attributes['data-id']);
    final title = _clean(item.text);
    if (id != null && id > 0 && title.isNotEmpty) {
      pinned.add(ForumPinnedPost(id: id, title: title));
    }
  }
  return ForumDetail(
    id: forumId,
    title: _clean(_text(document.querySelector('.forum-title'))),
    coverUrl: _imageSrc(document.querySelector('.cover img')),
    backgroundUrl: _clean(bgMatch?.group(1) ?? ''),
    followCount: _numberBefore(stats, '关注'),
    postCount: _numberBefore(stats, '帖子'),
    viewCount: _numberBefore(stats, '阅读'),
    refinementCount: _int(
          _text(document.querySelector('#refinements-counts')),
        ) ??
        0,
    followed: followed,
    shareUrl: _clean(
      document.querySelector('.share-hide')?.attributes['value'] ?? '',
    ),
    csrfToken: _clean(
      document.querySelector('meta[name="csrf-token"]')?.attributes['content'] ??
          '',
    ),
    pinnedPosts: pinned,
    postCreateUrl: postCreateUrl,
  );
}

String _resolveForumUrl(String href, {required int forumId}) {
  final base = Uri.parse('https://masiro.me/admin/forum?forum_id=$forumId');
  return base.resolve(href).toString();
}

/// 解析 `/admin/loadMorePost` 的 pure_data 响应。
///
/// 响应形如 `{code:1, html:[{...}, ...]}`；旧版本也会把列表放在 html 对象里，
/// 这里两种都兼容。
List<ForumPostItem> parseForumPostsJson(
  Map<String, dynamic> json, {
  required int forumId,
}) {
  final raw = json['html'];
  final values = switch (raw) {
    List() => raw,
    Map() => raw.values.toList(),
    _ => const <dynamic>[],
  };
  final posts = <ForumPostItem>[];
  for (final value in values) {
    if (value is! Map) {
      continue;
    }
    final map = Map<String, dynamic>.from(value);
    final id = _int(map['id']);
    if (id == null || id <= 0) {
      continue;
    }
    posts.add(
      ForumPostItem(
        id: id,
        forumId: _int(map['forum_id']) ?? forumId,
        title: _clean('${map['title'] ?? ''}'),
        contentHtml: '${map['content'] ?? ''}',
        authorName: _clean('${map['name'] ?? ''}'),
        authorAvatar: '${map['avatar'] ?? ''}',
        authorLevel: _int(map['level']) ?? 0,
        userId: _int(map['user_id']) ?? 0,
        createdAt: _parseDate(map['post_time'] ?? map['created_at']),
        type: _int(map['type']) ?? 1,
        refinement: _int(map['refinement']) == 1,
        replyCount: _int(map['reply_num']) ?? 0,
        viewCount: _int(map['count']) ?? 0,
        thumbUp: _int(map['thumb_up']) ?? 0,
        cost: _int(map['cost']) ?? 0,
        topPost: _int(map['top_post']) == 1,
        liked: _parseLiked(map),
      ),
    );
  }
  return posts;
}

/// 解析 `/admin/post?post_id=27766&page=1` 的主楼。
ForumPostDetail? parseForumPostDetail(
  String html, {
  required int postId,
}) {
  final document = html_parser.parse(html);
  final top = document.querySelector('.u-comment.top-comment') ??
      document.getElementById('comment-top-$postId');
  if (top == null) {
    return null;
  }
  final id = _int(top.attributes['data-id']) ?? postId;
  final content = top.querySelector('.u-comment-content');
  var title = _clean(_text(top.querySelector('.top-title')));
  if (title.isEmpty) {
    // 有些帖子没有单独标题（或标题与正文相同），站点不会输出 .top-title。
    // 用正文文本兜底，避免整页被判成解析失败。
    final body = _clean(_text(content));
    title = body.isEmpty
        ? '帖子 $postId'
        : (body.length > 60 ? '${body.substring(0, 60)}…' : body);
  }
  final thumb = top.querySelector('.u-thumb-button');
  final uncollect = document.querySelector('.uncollect');
  final collect = document.querySelector('.collect');
  final canManage = document.querySelector('.tag-list') != null ||
      document.querySelector('.delete-post') != null;
  bool offers(String selector) =>
      document.querySelectorAll(selector).any((e) => !_isHidden(e));
  final noticeClosed = !_isHidden(document.querySelector('.open_notice'));
  final levelLimited = !_isHidden(document.querySelector('.unlimit_lv'));
  final costLimited = !_isHidden(document.querySelector('.uncost'));
  final collected = uncollect != null
      ? !_isHidden(uncollect)
      : (collect != null && _isHidden(collect));
  return ForumPostDetail(
    id: id,
    forumId: _int(
          document.querySelector('#forum_id')?.attributes['value'],
        ) ??
        0,
    title: title,
    contentHtml: content?.innerHtml ?? '',
    authorName: _clean(
      top.attributes['data-name'] ??
          _text(top.querySelector('.u-comment-name')),
    ),
    authorAvatar: _clean(top.attributes['data-avatar'] ?? ''),
    userId: _int(top.attributes['data-uid']) ?? 0,
    createdAt: _parseDate(top.attributes['data-time-str']),
    likeCount: _int(
          top.querySelector('.u-thumb-button')?.attributes['data-count'],
        ) ??
        0,
    csrfToken: _clean(
      document.querySelector('meta[name="csrf-token"]')?.attributes['content'] ??
          '',
    ),
    liked: thumb?.classes.contains('cancel-thumbs-up') ?? false,
    collected: collected,
    canRate: offers('.u-create-rating'),
    shareUrl: _clean(
      document.querySelector('.share-hide')?.attributes['value'] ?? '',
    ),
    canManage: canManage,
    noticeClosed: noticeClosed,
    levelLimited: levelLimited,
    costLimited: costLimited,
    canSetNotice: offers('.close_notice, .open_notice'),
    canLimitLevel: offers('.limit_lv, .unlimit_lv'),
    canLimitCost: offers('.tag-list .cost, .tag-list .uncost'),
    canDelete: offers('.delete-post'),
    giveaway: _giveawayOutsideContent(document, top),
  );
}

/// 正文之外的撒币信息。正文和评论里的文字是用户写的，不能当真。
ForumGiveaway? _giveawayOutsideContent(Document document, Element top) {
  final own = top.clone(true)
    ..querySelectorAll('.u-comment-content, .top-title, script, style')
        .forEach((e) => e.remove());
  final inTop = parseForumGiveaway(own.text);
  if (inTop != null) {
    return inTop;
  }
  final rest = document.body?.clone(true)
    ?..querySelectorAll('.u-comment, .u-comment-content, script, style')
        .forEach((e) => e.remove());
  return rest == null ? null : parseForumGiveaway(rest.text);
}

/// 解析帖子页：正常帖子优先，否则识别付费墙。
ForumPostAccess? parseForumPostAccess(String html, {required int postId}) {
  final document = html_parser.parse(html);
  final detail = parseForumPostDetail(html, postId: postId);
  if (detail != null) {
    return ForumPostAccess(detail: detail);
  }
  final payButton = document.querySelector('.hint-btn.pay');
  final costInput = document.querySelector('input.cost');
  final typeInput = document.querySelector('input.type');
  final objectInput = document.querySelector('input.object_id');
  if (payButton == null && costInput == null && objectInput == null) {
    return null;
  }
  final hintElement = document.querySelector('.error-box .hint') ??
      document.querySelector('.hint');
  final anchor = hintElement?.querySelector('a');
  var title = _clean(_text(anchor));
  if (title.isEmpty) {
    title = _clean(_text(hintElement));
  }
  final hint = _clean(_text(hintElement));
  final cost = _int(costInput?.attributes['value']);
  final type = _int(typeInput?.attributes['value']);
  final objectId = _int(objectInput?.attributes['value']);
  if (cost == null || type == null || objectId == null || objectId <= 0) {
    return null;
  }
  final csrf = _clean(
        document.querySelector('input.csrf')?.attributes['value'] ??
            document
                .querySelector('meta[name="csrf-token"]')
                ?.attributes['content'] ??
            '',
      );
  return ForumPostAccess(
    paywall: ForumPostPaywall(
      postId: postId,
      title: title,
      cost: cost,
      type: type,
      objectId: objectId,
      csrfToken: csrf,
      hint: hint,
    ),
  );
}

bool _isHidden(Element? element) {
  final style = (element?.attributes['style'] ?? '').toLowerCase();
  return style.contains('display: none') || style.contains('display:none');
}

bool _parseLiked(Map<String, dynamic> map) {
  for (final key in const ['liked', 'is_liked', 'is_like']) {
    final value = map[key];
    if (value == true || value == 1 || value == '1') {
      return true;
    }
  }
  return false;
}

String _text(Element? element) => element?.text ?? '';

String _attr(Element? element, String name) =>
    element?.attributes[name]?.trim() ?? '';

String _imageSrc(Element? element) {
  final lazy = element?.attributes['data-src']?.trim() ?? '';
  if (lazy.isNotEmpty) {
    return lazy;
  }
  final original = element?.attributes['data-original']?.trim() ?? '';
  if (original.isNotEmpty) {
    return original;
  }
  return _attr(element, 'src');
}

String _clean(String value) => value.replaceAll(RegExp(r'\s+'), ' ').trim();

int? _int(Object? value) {
  if (value == null) {
    return null;
  }
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse('$value'.trim());
}

int _numberBefore(String text, String label) {
  final match = RegExp('(\\d+)\\s*$label').firstMatch(text);
  return _int(match?.group(1)) ?? 0;
}

DateTime? _parseDate(Object? raw) {
  final value = '${raw ?? ''}'.trim();
  if (value.isEmpty) {
    return null;
  }
  return DateTime.tryParse(value);
}

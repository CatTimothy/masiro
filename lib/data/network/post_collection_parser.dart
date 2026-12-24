import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

/// 论坛收藏里的一则论坛。
class ForumCollectionItem {
  const ForumCollectionItem({
    required this.id,
    required this.title,
    required this.coverUrl,
  });

  final int id;
  final String title;
  final String coverUrl;

  factory ForumCollectionItem.fromCacheJson(Map<String, dynamic> json) {
    return ForumCollectionItem(
      id: _int(json['id']) ?? 0,
      title: '${json['title'] ?? ''}',
      coverUrl: '${json['coverUrl'] ?? ''}',
    );
  }

  Map<String, Object?> toCacheJson() => <String, Object?>{
        'id': id,
        'title': title,
        'coverUrl': coverUrl,
      };
}

/// 论坛收藏里的一则帖子。
class PostCollectionItem {
  const PostCollectionItem({
    required this.id,
    required this.userId,
    required this.authorName,
    required this.authorAvatar,
    required this.authorLevel,
    required this.timeText,
    required this.tag,
    required this.title,
    required this.contentHtml,
    required this.replyCount,
    required this.viewCount,
  });

  final int id;
  final int userId;
  final String authorName;
  final String authorAvatar;
  final int authorLevel;
  final String timeText;
  final String tag;
  final String title;
  final String contentHtml;
  final int replyCount;
  final int viewCount;

  factory PostCollectionItem.fromCacheJson(Map<String, dynamic> json) {
    return PostCollectionItem(
      id: _int(json['id']) ?? 0,
      userId: _int(json['userId']) ?? 0,
      authorName: '${json['authorName'] ?? ''}',
      authorAvatar: '${json['authorAvatar'] ?? ''}',
      authorLevel: _int(json['authorLevel']) ?? 0,
      timeText: '${json['timeText'] ?? ''}',
      tag: '${json['tag'] ?? ''}',
      title: '${json['title'] ?? ''}',
      contentHtml: '${json['contentHtml'] ?? ''}',
      replyCount: _int(json['replyCount']) ?? 0,
      viewCount: _int(json['viewCount']) ?? 0,
    );
  }

  Map<String, Object?> toCacheJson() => <String, Object?>{
        'id': id,
        'userId': userId,
        'authorName': authorName,
        'authorAvatar': authorAvatar,
        'authorLevel': authorLevel,
        'timeText': timeText,
        'tag': tag,
        'title': title,
        'contentHtml': contentHtml,
        'replyCount': replyCount,
        'viewCount': viewCount,
      };
}

/// `/admin/postCollection` 两个子标签的数据。
class PostCollectionData {
  const PostCollectionData({
    required this.forums,
    required this.posts,
    required this.csrfToken,
  });

  final List<ForumCollectionItem> forums;
  final List<PostCollectionItem> posts;
  final String csrfToken;

  factory PostCollectionData.fromCacheJson(Map<String, dynamic> json) {
    final forumRaw = json['forums'];
    final postRaw = json['posts'];
    return PostCollectionData(
      forums: <ForumCollectionItem>[
        if (forumRaw is List)
          for (final value in forumRaw)
            if (value is Map)
              ForumCollectionItem.fromCacheJson(
                Map<String, dynamic>.from(value),
              ),
      ],
      posts: <PostCollectionItem>[
        if (postRaw is List)
          for (final value in postRaw)
            if (value is Map)
              PostCollectionItem.fromCacheJson(
                Map<String, dynamic>.from(value),
              ),
      ],
      csrfToken: '${json['csrfToken'] ?? ''}',
    );
  }

  Map<String, Object?> toCacheJson() => <String, Object?>{
        'forums': [for (final forum in forums) forum.toCacheJson()],
        'posts': [for (final post in posts) post.toCacheJson()],
        'csrfToken': csrfToken,
      };
}

PostCollectionData parsePostCollection(String html) {
  final document = html_parser.parse(html);
  final forums = <ForumCollectionItem>[];
  for (final element in document.querySelectorAll('.forum-li')) {
    final id = _int(element.attributes['data-id']);
    if (id == null || id <= 0) {
      continue;
    }
    final title = _clean(_text(element));
    if (title.isEmpty) {
      continue;
    }
    forums.add(
      ForumCollectionItem(
        id: id,
        title: title,
        coverUrl: _attr(element.querySelector('.logo-img'), 'src'),
      ),
    );
  }

  final posts = <PostCollectionItem>[];
  for (final box in document.querySelectorAll('.post-box')) {
    final body = box.querySelector('.post-body');
    final id = _int(body?.attributes['data-pid']);
    if (id == null || id <= 0) {
      continue;
    }
    final footer = _clean(_text(box.querySelector('.post-footer')));
    final replyCount = _firstInt(RegExp(r'评论\s*\((\d+)\)'), footer);
    final viewCount = _firstInt(RegExp(r'阅\s*读\s*\((\d+)\)'), footer);
    posts.add(
      PostCollectionItem(
        id: id,
        userId: _int(body?.attributes['data-uid']) ?? 0,
        authorName: _clean(_text(box.querySelector('.user-name'))),
        authorAvatar: _attr(box.querySelector('.head-pic'), 'src'),
        authorLevel: _level(_text(box.querySelector('.user-lev'))),
        timeText: _clean(_text(box.querySelector('.time'))),
        tag: _clean(_text(box.querySelector('.post-tag'))),
        title: _clean(_text(box.querySelector('.post-content b'))),
        contentHtml:
            box.querySelector('.content-text')?.innerHtml ?? '',
        replyCount: replyCount,
        viewCount: viewCount,
      ),
    );
  }
  return PostCollectionData(
    forums: forums,
    posts: posts,
    csrfToken: _clean(
      document.querySelector('meta[name="csrf-token"]')?.attributes['content'] ??
          '',
    ),
  );
}

String _text(Element? element) => element?.text ?? '';

String _attr(Element? element, String name) =>
    element?.attributes[name]?.trim() ?? '';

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

int _level(String raw) {
  final match = RegExp(r'\d+').firstMatch(raw);
  return int.tryParse(match?.group(0) ?? '') ?? 0;
}

int _firstInt(RegExp pattern, String text) {
  final match = pattern.firstMatch(text);
  return int.tryParse(match?.group(1) ?? '') ?? 0;
}

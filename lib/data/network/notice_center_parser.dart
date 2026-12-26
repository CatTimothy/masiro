import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:masiro/data/repository/model/notice_center.dart';

/// 读取消息中心页面里的 CSRF token。
String parseNoticeCsrfToken(String html) {
  final document = html_parser.parse(html);
  return document.querySelector('input.csrf')?.attributes['value']?.trim() ?? '';
}

Map<int, String> _parseNovelTitleMap(Map<String, dynamic> json) {
  final result = <int, String>{};
  void visit(dynamic node) {
    if (node is List) {
      if (node.length >= 2) {
        final id = _asInt(node[0]);
        final title = _plainHtmlText(node[1]?.toString() ?? '');
        if (id != null && id > 0) {
          if (title.isNotEmpty) {
            result[id] = title;
          } else {
            result.putIfAbsent(id, () => '');
          }
        }
      }
      for (final child in node) {
        visit(child);
      }
      return;
    }
    if (node is! Map) {
      return;
    }
    final id = _asInt(node['id'] ?? node['novel_id'] ?? node['novelId']);
    final rawTitle = node['title'] ??
        node['name'] ??
        node['novel_title'] ??
        node['novelTitle'];
    final title = _plainHtmlText(rawTitle?.toString() ?? '');
    if (id != null && id > 0 && title.isNotEmpty) {
      result[id] = title;
      return;
    }
    if (id != null && id > 0) {
      result.putIfAbsent(id, () => '');
    }
    for (final entry in node.entries) {
      final keyId = _asInt(entry.key);
      if (keyId != null && keyId > 0 && entry.value is String) {
        final title = _plainHtmlText(entry.value.toString());
        result[keyId] = title;
        continue;
      }
      if (entry.value is Map || entry.value is List) {
        visit(entry.value);
      }
    }
  }

  for (final key in [
    'collections',
    'collection',
    'novels',
    'novelList',
    'myNovels',
  ]) {
    final value = json[key];
    if (value != null) {
      visit(value);
    }
  }
  return result;
}

/// 接口里的关注小说（标题可能为空，仍需用于回补历史章节）。
Map<int, String> parseNovelCollections(Map<String, dynamic> json) {
  return _parseNovelTitleMap(json);
}

/// 关注小说更新接口（/admin/novelUpdateList）返回的列表。
List<NoticeItem> parseNovelUpdateList(
  Map<String, dynamic> json, {
  Map<int, String>? collectionTitles,
}) {
  final titleById = collectionTitles ?? _parseNovelTitleMap(json);
  final updates = json['novelUpdateList'];
  if (updates is! List) {
    return const [];
  }
  final result = <NoticeItem>[];
  final seen = <String>{};
  for (final raw in updates) {
    if (raw is! List || raw.length < 5) {
      continue;
    }
    final chapterId = _asInt(raw[0]);
    if (chapterId == null || chapterId <= 0) {
      continue;
    }
    final id = '$chapterId';
    if (!seen.add(id)) {
      continue;
    }
    final novelId = _asInt(raw[1]) ?? 0;
    final novelTitle = titleById[novelId];
    // 站点接口会把全站更新一起返回，主站 JS 也只保留 collections 里的
    // 关注小说。之前不过滤就会冒出大量“小说 1304”。
    if (novelTitle == null || novelTitle.isEmpty) {
      continue;
    }
    final displayTitle = novelTitle;
    final chapterTitle = _plainHtmlText(raw[2]?.toString() ?? '');
    final chapterDesc = _plainHtmlText(raw[3]?.toString() ?? '');
    final latest = [chapterTitle, chapterDesc]
        .where((part) => part.isNotEmpty)
        .join(' ');
    final content = latest.isEmpty
        ? '您关注的小说《$displayTitle》已更新。'
        : '您关注的小说《$displayTitle》已更新，最新话：$latest';
    result.add(
      NoticeItem(
        id: id,
        tab: NoticeTab.novelUpdate,
        title: '您关注的小说已更新',
        content: content,
        createdAt: _parseTime(raw[4]),
        avatar: '',
        userName: '',
        userId: 0,
        targetUrl: '/admin/novelReading?cid=$chapterId',
        contextText: '',
        novelId: novelId,
        novelTitle: novelTitle,
      ),
    );
  }
  return result;
}

/// 小说更新页服务端渲染的列表，作为接口没有数据时的兜底。
List<NoticeItem> parseNoticePageNovelUpdates(String html) {
  final document = html_parser.parse(html);
  final elements = document.querySelectorAll('.myNovel-box .sys-notice');
  final result = <NoticeItem>[];
  final seen = <String>{};
  for (var index = 0; index < elements.length; index++) {
    final element = elements[index];
    final href = _findTargetUrl(element);
    final content = _plainText(element.querySelector('.sys_notice_content'));
    if (content.isEmpty) {
      continue;
    }
    final title = element.querySelector('.notice_name')?.text.trim() ?? '';
    final chapterId = _chapterIdFromUrl(href);
    final id = chapterId != null ? '$chapterId' : 'novel-page-$index';
    if (!seen.add(id)) {
      continue;
    }
    result.add(
      NoticeItem(
        id: id,
        tab: NoticeTab.novelUpdate,
        title: title.isEmpty ? '您关注的小说已更新' : title,
        content: content,
        createdAt: _nodeTime(element.querySelector('.time')),
        avatar: '',
        userName: '',
        userId: 0,
        targetUrl: href,
        contextText: '',
      ),
    );
  }
  return result;
}

/// 系统消息列表接口返回的 HTML。
NoticePage parseSystemNoticePage(Map<String, dynamic> json) {
  final page = _asInt(json['page']) ?? 1;
  final pages = _asInt(json['pages']) ?? 0;
  final total = _asInt(json['total']) ?? 0;
  final html = json['html']?.toString() ?? '';
  return NoticePage(
    items: _parseSystemItems(html),
    page: page,
    pages: pages,
    total: total,
  );
}

/// 回复消息列表接口返回的 HTML。
NoticePage parseReplyNoticePage(Map<String, dynamic> json) {
  final page = _asInt(json['page']) ?? 1;
  final pages = _asInt(json['pages']) ?? 0;
  final total = _asInt(json['total']) ?? 0;
  final html = json['html']?.toString() ?? '';
  return NoticePage(
    items: _parseReplyItems(html),
    page: page,
    pages: pages,
    total: total,
  );
}

/// /admin/myNotice 返回的未读总数（系统消息 + 回复）。
int parseUnreadNoticeCount(Map<String, dynamic> json) {
  final counts = parseUnreadNoticeBreakdown(json);
  return counts.system + counts.reply;
}

/// /admin/myNotice 的单条未读数拆分，供消息中心各 Tab 使用。
({int system, int reply}) parseUnreadNoticeBreakdown(
  Map<String, dynamic> json,
) {
  final systemCount = _asInt(json['sys_unread_num']);
  final replyCount = _asInt(json['notice_unread_num']);
  return (
    system: systemCount ?? _unreadItems(json['sys']),
    reply: replyCount ?? _unreadItems(json['notice']),
  );
}

int _unreadItems(dynamic value) {
  if (value is! List) {
    return 0;
  }
  var count = 0;
  for (final raw in value) {
    if (raw is! Map) {
      continue;
    }
    final read = raw['is_read'] ?? raw['readStatus'] ?? raw['read_status'];
    if (read == false ||
        read == 0 ||
        read == '0' ||
        read == 'false') {
      count++;
    }
  }
  return count;
}

/// 从回复通知的中间页找出来源小说/章节地址。
String parseNoticeMiddleSourceUrl(String html) {
  if (html.trim().isEmpty) {
    return '';
  }
  final document = html_parser.parse(html);
  // 中间页顶部的来源条不是 <a>，而是带 data-nid/data-cid/data-pid/
  // data-type 的 span；type 1=小说、2=章节、3=帖子（见 notice-middle-page.js）。
  final fromArea = document.querySelector('.from_area');
  if (fromArea != null) {
    final type = _asInt(fromArea.attributes['data-type']);
    final novelId = _asInt(fromArea.attributes['data-nid']);
    final chapterId = _asInt(fromArea.attributes['data-cid']);
    final postId = _asInt(fromArea.attributes['data-pid']);
    if (type == 1 && novelId != null && novelId > 0) {
      return '/admin/novelView?novel_id=$novelId';
    }
    if (type == 2 && chapterId != null && chapterId > 0) {
      return '/admin/novelReading?cid=$chapterId';
    }
    if (type == 3 && postId != null && postId > 0) {
      return '/admin/post?post_id=$postId';
    }
  }
  for (final anchor in document.querySelectorAll('a[href]')) {
    final href = anchor.attributes['href']?.trim() ?? '';
    if (href.isEmpty || href.startsWith('javascript:')) {
      continue;
    }
    final uri = Uri.tryParse(href);
    if (uri == null) {
      continue;
    }
    if ((uri.path == '/admin/novelReading' &&
            (uri.queryParameters['cid']?.isNotEmpty ?? false)) ||
        (uri.path == '/admin/novelView' &&
            (uri.queryParameters['novel_id']?.isNotEmpty ?? false)) ||
        (uri.path == '/admin/post' &&
            (uri.queryParameters['post_id']?.isNotEmpty ?? false))) {
      return href;
    }
  }

  // 有些页面把来源地址放在 onclick / data-* / JS 字符串里，不再是标准
  // 锚点；直接从原始 HTML 里兜底找 URL 片段。
  final normalized = html
      .replaceAll(r'\/', '/')
      .replaceAll(r'\u002F', '/')
      .replaceAll(r'\u002f', '/');
  final candidates = <({int index, String url})>[];
  for (final match
      in RegExp(r'novelReading\?cid=(\d+)').allMatches(normalized)) {
    candidates.add((
      index: match.start,
      url: '/admin/novelReading?cid=${match.group(1)}',
    ),);
  }
  for (final match
      in RegExp(r'novelView\?novel_id=(\d+)').allMatches(normalized)) {
    candidates.add((
      index: match.start,
      url: '/admin/novelView?novel_id=${match.group(1)}',
    ),);
  }
  for (final match
      in RegExp(r'post\?post_id=(\d+)').allMatches(normalized)) {
    candidates.add((
      index: match.start,
      url: '/admin/post?post_id=${match.group(1)}',
    ),);
  }
  if (candidates.isEmpty) {
    return '';
  }
  candidates.sort((a, b) => a.index.compareTo(b.index));
  return candidates.first.url;
}

/// 解析中间页：来源地址 + 目标评论/顶层评论，供原生评论区定位。
NoticeMiddleInfo parseNoticeMiddleInfo(String html) {
  if (html.trim().isEmpty) {
    return const NoticeMiddleInfo(
      url: '',
      type: 0,
      novelId: 0,
      chapterId: 0,
      postId: 0,
    );
  }
  final document = html_parser.parse(html);
  final fromArea =
      document.querySelector('.from_area') ?? document.querySelector('.from-area');
  var url = parseNoticeMiddleSourceUrl(html);
  var type = _asInt(document.getElementById('type')?.attributes['value']) ??
      _asInt(fromArea?.attributes['data-type']) ??
      0;
  var novelId =
      _asInt(document.getElementById('novel_id')?.attributes['value']) ??
          _asInt(fromArea?.attributes['data-nid']) ??
          0;
  var chapterId =
      _asInt(document.getElementById('chapter_id')?.attributes['value']) ??
          _asInt(fromArea?.attributes['data-cid']) ??
          0;
  var postId = _asInt(document.getElementById('post_id')?.attributes['value']) ??
      _asInt(fromArea?.attributes['data-pid']) ??
      0;
  final parsedUrl = Uri.tryParse(url);
  if (type == 0 && parsedUrl != null) {
    switch (parsedUrl.path) {
      case '/admin/novelView':
        type = 1;
      case '/admin/novelReading':
        type = 2;
      case '/admin/post':
        type = 3;
    }
  }
  if (parsedUrl != null) {
    novelId = novelId > 0
        ? novelId
        : int.tryParse(parsedUrl.queryParameters['novel_id'] ?? '') ?? 0;
    chapterId = chapterId > 0
        ? chapterId
        : int.tryParse(parsedUrl.queryParameters['cid'] ?? '') ?? 0;
    postId = postId > 0
        ? postId
        : int.tryParse(parsedUrl.queryParameters['post_id'] ?? '') ?? 0;
  }

  if (url.isEmpty) {
    if (type == 1 && novelId > 0) {
      url = '/admin/novelView?novel_id=$novelId';
    } else if (type == 2 && chapterId > 0) {
      url = '/admin/novelReading?cid=$chapterId';
    } else if (type == 3 && postId > 0) {
      url = '/admin/post?post_id=$postId';
    }
  }

  final rollTo = _asInt(
    document.getElementById('roll_to')?.attributes['value'],
  );
  int? topCommentId;
  if (rollTo != null && rollTo > 0) {
    final target = document.querySelector(
      '.notice_content[data-id="$rollTo"]',
    );
    topCommentId = _asInt(target?.attributes['data-top']);
    if (topCommentId == null || topCommentId <= 0) {
      topCommentId = rollTo;
    }
  }
  return NoticeMiddleInfo(
    url: url,
    type: type,
    novelId: novelId,
    chapterId: chapterId,
    postId: postId,
    commentId: rollTo != null && rollTo > 0 ? rollTo : null,
    topCommentId: topCommentId,
  );
}

/// 仅在解析不到来源时写日志，便于定位页面上真正的来源入口。
String parseNoticeMiddleDebug(String html) {
  final document = html_parser.parse(html);
  final anchors = document
      .querySelectorAll('a[href]')
      .take(20)
      .map((anchor) {
        final text = anchor.text.replaceAll(RegExp(r'\s+'), ' ').trim();
        final href = anchor.attributes['href']?.trim() ?? '';
        return '${text.length > 40 ? text.substring(0, 40) : text}->$href';
      })
      .join(' | ');
  final marker = html.indexOf('来自小说');
  final snippet = marker < 0
      ? ''
      : html.substring(
          marker - 300 < 0 ? 0 : marker - 300,
          marker + 300 > html.length ? html.length : marker + 300,
        ).replaceAll(RegExp(r'\s+'), ' ');
  return 'anchors=$anchors snippet=$snippet';
}

String _stableNoticeId(
  String prefix,
  Element element,
  String title,
  String content,
  String targetUrl,
) {
  final dataId = element.attributes['data-id']?.trim() ?? '';
  if (dataId.isNotEmpty) {
    return '$prefix-$dataId';
  }
  final time = element.querySelector('.time')?.attributes['data-time'] ?? '';
  final hash = sha1.convert(
    utf8.encode('$title\n$content\n$targetUrl\n$time'),
  );
  return '$prefix-$hash';
}

List<NoticeItem> _parseSystemItems(String html) {
  if (html.trim().isEmpty) {
    return const [];
  }
  final document = html_parser.parse(html);
  final elements = document.querySelectorAll('.sys-notice');
  final result = <NoticeItem>[];
  for (final element in elements) {
    final content = _plainText(element.querySelector('.sys_notice_content'));
    if (content.isEmpty) {
      continue;
    }
    final title = element.querySelector('.notice_name')?.text.trim() ?? '';
    final targetUrl = _findTargetUrl(element);
    result.add(
      NoticeItem(
        id: _stableNoticeId('system', element, title, content, targetUrl),
        tab: NoticeTab.system,
        title: title.isEmpty ? '系统消息' : title,
        content: content,
        createdAt: _nodeTime(element.querySelector('.time')),
        avatar: '',
        userName: '',
        userId: 0,
        targetUrl: targetUrl,
        contextText: '',
      ),
    );
  }
  return result;
}

List<NoticeItem> _parseReplyItems(String html) {
  if (html.trim().isEmpty) {
    return const [];
  }
  final document = html_parser.parse(html);
  final elements = document.querySelectorAll('.notice');
  final result = <NoticeItem>[];
  for (final element in elements) {
    final content = _plainText(element.querySelector('.notice_content'));
    if (content.isEmpty) {
      continue;
    }
    final elementId = element.attributes['data-id']?.trim() ?? '';
    final primaryUrl = _findTargetUrl(element);
    final avatarNode = element.querySelector('img.avatar');
    final userNode = element.querySelector('[data-uid]');
    final name = element.querySelector('.notice_name')?.text.trim() ?? '';
    final id = elementId.isNotEmpty
        ? elementId
        : _noticeIdFromUrl(primaryUrl) ??
            _stableNoticeId('reply', element, name, content, primaryUrl);
    final myComment = _plainText(element.querySelector('.reply-object'));
    final fromArea = _plainText(element.querySelector('.from-area'));
    final fromAnchor = element
        .querySelector('.from-area a[href]')
        ?.attributes['href']
        ?.trim();
    final middleUrl = primaryUrl.isNotEmpty
        ? primaryUrl
        : elementId.isNotEmpty
            ? '/admin/noticeMiddlePage?notice_id=$elementId'
            : '';
    final targetUrl =
        (fromAnchor != null && fromAnchor.isNotEmpty) ? fromAnchor : middleUrl;
    result.add(
      NoticeItem(
        id: id,
        tab: NoticeTab.reply,
        title: name,
        content: content,
        createdAt: _nodeTime(element.querySelector('.time')),
        avatar: avatarNode?.attributes['src']?.trim() ?? '',
        userName: name,
        userId: _asInt(userNode?.attributes['data-uid']) ?? 0,
        targetUrl: targetUrl,
        contextText: [myComment, fromArea]
            .where((part) => part.isNotEmpty)
            .join('\n'),
      ),
    );
  }
  return result;
}

String _plainText(Element? element) {
  if (element == null) {
    return '';
  }
  return _plainHtmlText(element.innerHtml);
}

String _plainHtmlText(String input) {
  if (input.isEmpty) {
    return '';
  }
  final withLineBreaks = input.replaceAll(
    RegExp(r'<br\s*/?>', caseSensitive: false),
    ' ',
  );
  final text = html_parser.parseFragment(withLineBreaks).text ?? '';
  return text.replaceAll(RegExp(r'\s+'), ' ').trim();
}

Element? _closestAnchor(Element element) {
  Element? cursor = element;
  while (cursor != null) {
    if (cursor.localName == 'a') {
      return cursor;
    }
    final parent = cursor.parent;
    cursor = parent is Element ? parent : null;
  }
  return null;
}

String _findTargetUrl(Element element) {
  final candidates = <String?>[
    _closestAnchor(element)?.attributes['href'],
    element.querySelector('a[href]')?.attributes['href'],
    element.querySelector('.sys_notice_content a[href]')?.attributes['href'],
  ];
  for (final candidate in candidates) {
    final value = candidate?.trim() ?? '';
    if (value.isNotEmpty && !value.startsWith('javascript:')) {
      return value;
    }
  }
  return '';
}

int? _chapterIdFromUrl(String url) {
  if (url.isEmpty) {
    return null;
  }
  final uri = Uri.tryParse(url);
  if (uri == null) {
    return null;
  }
  return _asInt(uri.queryParameters['cid']);
}

String? _noticeIdFromUrl(String url) {
  if (url.isEmpty) {
    return null;
  }
  final uri = Uri.tryParse(url);
  return uri?.queryParameters['notice_id'];
}

DateTime? _nodeTime(Element? element) {
  if (element == null) {
    return null;
  }
  return _parseTime(element.attributes['data-time'] ?? element.text);
}

DateTime? _parseTime(dynamic raw) {
  if (raw == null) {
    return null;
  }
  final text = raw.toString().trim();
  if (text.isEmpty) {
    return null;
  }
  final seconds = int.tryParse(text);
  if (seconds != null) {
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  }
  return DateTime.tryParse(text.replaceFirst(' ', 'T'));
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

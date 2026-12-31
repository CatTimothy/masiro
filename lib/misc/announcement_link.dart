/// 公告列表/详情链接解析。站点链接既可能带域名，也可能是 `/admin/...` 相对路径。
int? announcementIdFromUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || uri.path != '/admin/announcementPage') {
    return null;
  }
  final id = int.tryParse(uri.queryParameters['ann_id'] ?? '');
  return id != null && id > 0 ? id : null;
}

bool isAnnouncementListUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  return uri != null && uri.path == '/admin/announcementListShow';
}

String announcementShareLink(int id) =>
    'https://masiro.me/admin/announcementPage?ann_id=$id';

/// 作品的分享短链。
String novelShareLink(int novelId) => 'https://masi.ro/n$novelId';

/// 章节的分享短链。
String chapterShareLink(int chapterId) => 'https://masi.ro/c$chapterId';

/// 论坛板块的分享短链。
String forumShareLink(int forumId) => 'https://masi.ro/f$forumId';

/// 帖子的分享短链。
String postShareLink(int postId) => 'https://masi.ro/p$postId';

String announcementShareText({required int id, String title = ''}) {
  final link = announcementShareLink(id);
  final cleanTitle = title.trim();
  return cleanTitle.isEmpty ? link : '$cleanTitle\n$link';
}

/// 解析公告正文里的相对链接；站点内容一律按 masiro.me 处理。
String absoluteMasiroUrl(String raw) {
  final url = raw.trim();
  if (url.startsWith('http://') || url.startsWith('https://')) {
    return url;
  }
  if (url.startsWith('//')) {
    return 'https:$url';
  }
  return 'https://masiro.me${url.startsWith('/') ? '' : '/'}$url';
}

bool _isMasiroHost(String host) {
  return host == 'masiro.me' ||
      host.endsWith('.masiro.me') ||
      host == 'masiro.moe' ||
      host.endsWith('.masiro.moe') ||
      host == 'masi.ro' ||
      host.endsWith('.masi.ro');
}

/// 从站内链接里取小说详情 ID。
///
/// 支持 `/admin/novelView?novel_id=N` 以及 masi.ro 的
/// `/nN` 短链（及其跳转后的 `/shareLinks/nN`）。
int? novelIdFromUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null) {
    return null;
  }
  final host = uri.host.toLowerCase();
  if (!_isMasiroHost(host)) {
    return null;
  }
  if (uri.path == '/admin/novelView') {
    final id = int.tryParse(uri.queryParameters['novel_id'] ?? '');
    return id != null && id > 0 ? id : null;
  }
  final match = RegExp(r'^(?:/shareLinks)?/n(\d+)/?$').firstMatch(uri.path);
  if (match != null) {
    final id = int.tryParse(match.group(1)!);
    return id != null && id > 0 ? id : null;
  }
  return null;
}

/// 从站内章节链接取章节 ID。
///
/// 支持 `/admin/novelReading?cid=N`、`?chapter_id=N` 的兼容写法，
/// 以及 masi.ro / masiro.me 的 `/cN` 短链。
int? chapterIdFromUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null) {
    return null;
  }
  if (uri.path == '/admin/novelReading') {
    final id = int.tryParse(
      uri.queryParameters['cid'] ?? uri.queryParameters['chapter_id'] ?? '',
    );
    return id != null && id > 0 ? id : null;
  }
  final host = uri.host.toLowerCase();
  if (!_isMasiroHost(host)) {
    return null;
  }
  final match = RegExp(r'^(?:/shareLinks)?/c(\d+)/?$').firstMatch(uri.path);
  if (match != null) {
    final id = int.tryParse(match.group(1)!);
    return id != null && id > 0 ? id : null;
  }
  return null;
}

/// 是否属于真白萌站内域名。
bool isMasiroInternalUrl(String raw) {
  final host = Uri.tryParse(raw.trim())?.host.toLowerCase() ?? '';
  return _isMasiroHost(host);
}

/// 从论坛链接取 forum_id。
int? forumIdFromUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null) {
    return null;
  }
  if (uri.path == '/admin/forum') {
    final id = int.tryParse(uri.queryParameters['forum_id'] ?? '');
    return id != null && id > 0 ? id : null;
  }
  final host = uri.host.toLowerCase();
  if (_isMasiroHost(host)) {
    final match = RegExp(r'^/f(\d+)/?$').firstMatch(uri.path);
    if (match != null) {
      final id = int.tryParse(match.group(1)!);
      return id != null && id > 0 ? id : null;
    }
  }
  return null;
}

/// 从帖子链接取 post_id。
int? postIdFromUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null) {
    return null;
  }
  if (uri.path == '/admin/post') {
    final id = int.tryParse(uri.queryParameters['post_id'] ?? '');
    return id != null && id > 0 ? id : null;
  }
  final host = uri.host.toLowerCase();
  if (!_isMasiroHost(host)) {
    return null;
  }
  final match = RegExp(r'^/p(\d+)/?$').firstMatch(uri.path);
  if (match != null) {
    final id = int.tryParse(match.group(1)!);
    return id != null && id > 0 ? id : null;
  }
  return null;
}


/// 从任意文本里提取第一个 http(s) / masiro 链接。
String? firstLinkInText(String raw) {
  final match = RegExp(
    r'''(?:https?://|masiro://)[^\s<>"']+|(?:www\.)?(?:masiro\.me|masiro\.moe|masi\.ro)(?:/[^\s<>"']*)?''',
    caseSensitive: false,
  ).firstMatch(raw);
  if (match == null) {
    return null;
  }
  var link = match.group(0)!.replaceFirst(RegExp(r'[),.;，。；）】]+$'), '');
  if (!RegExp(r'^[a-z]+://', caseSensitive: false).hasMatch(link)) {
    link = 'https://$link';
  }
  return link;
}

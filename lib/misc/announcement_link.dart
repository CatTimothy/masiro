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

String announcementShareText({required int id, String title = ''}) {
  final link = announcementShareLink(id);
  final cleanTitle = title.trim();
  return cleanTitle.isEmpty ? link : '$cleanTitle\n$link';
}

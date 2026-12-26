import 'package:html/parser.dart' as html_parser;
import 'package:masiro/misc/announcement_link.dart';

/// 原生公告列表项。
class AnnouncementListItem {
  const AnnouncementListItem({
    required this.id,
    required this.title,
    this.summary = '',
    this.publishedAt,
  });

  final int id;
  final String title;
  final String summary;
  final DateTime? publishedAt;
}

/// 原生公告详情。
class AnnouncementDetail {
  const AnnouncementDetail({
    required this.id,
    required this.title,
    this.author = '',
    this.publishedAt,
    this.contentHtml = '',
  });

  final int id;
  final String title;
  final String author;
  final DateTime? publishedAt;
  final String contentHtml;
}

/// 解析 `/admin/announcementListShow`。
List<AnnouncementListItem> parseAnnouncementList(String html) {
  if (html.trim().isEmpty) {
    return const [];
  }
  final document = html_parser.parse(html);
  final items = <AnnouncementListItem>[];
  for (final node in document.querySelectorAll('.layui-colla-item')) {
    final titleNode = node.querySelector('.layui-colla-title');
    final contentNode = node.querySelector('.layui-colla-content');
    final anchor = contentNode?.querySelector('a[href]');
    final id = announcementIdFromUrl(anchor?.attributes['href'] ?? '');
    if (titleNode == null || id == null) {
      continue;
    }
    final title = _clean(titleNode.text);
    if (title.isEmpty) {
      continue;
    }
    final anchorText = _clean(anchor?.text);
    var summary = _clean(contentNode?.text);
    if (anchorText.isNotEmpty && summary.endsWith(anchorText)) {
      summary = summary.substring(0, summary.length - anchorText.length).trim();
    }
    final time = titleNode.querySelector('data-time')?.attributes['time'];
    items.add(
      AnnouncementListItem(
        id: id,
        title: title,
        summary: summary,
        publishedAt: _parseUnixTime(time),
      ),
    );
  }
  return items;
}

/// 解析 `/admin/announcementPage?ann_id=...`。
AnnouncementDetail? parseAnnouncementDetail(
  String html, {
  int? announcementId,
}) {
  if (html.trim().isEmpty) {
    return null;
  }
  final document = html_parser.parse(html);
  final title = _clean(document.querySelector('.card-head')?.text);
  if (title.isEmpty || announcementId == null || announcementId <= 0) {
    return null;
  }
  final body = document.querySelector('.card-body');
  var contentHtml = body?.innerHtml ?? '';
  contentHtml = contentHtml.replaceAll(
    RegExp(r'<script[\s\S]*?</script>', caseSensitive: false),
    '',
  );
  return AnnouncementDetail(
    id: announcementId,
    title: title,
    author: _clean(document.querySelector('.author')?.text),
    publishedAt: _parseUnixTime(
      document.querySelector('.author data-time')?.attributes['time'],
    ),
    contentHtml: contentHtml,
  );
}

DateTime? _parseUnixTime(String? raw) {
  final seconds = int.tryParse((raw ?? '').trim());
  if (seconds == null || seconds <= 0) {
    return null;
  }
  return DateTime.fromMillisecondsSinceEpoch(
    seconds * 1000,
    isUtc: true,
  ).toLocal();
}

String _clean(String? value) {
  return (value ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
}

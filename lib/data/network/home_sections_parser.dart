import 'package:html/parser.dart' as html_parser;
import 'package:masiro/misc/html_text.dart';

/// 首页「公告」条目。
class Announcement {
  const Announcement({required this.title, required this.url});

  factory Announcement.fromJson(Map<String, dynamic> json) {
    return Announcement(
      title: json['title'] as String? ?? '',
      url: json['url'] as String? ?? '',
    );
  }

  final String title;
  final String url;

  Map<String, Object?> toJson() => <String, Object?>{
        'title': title,
        'url': url,
      };
}

/// 首页「小说推荐 / 论坛推荐」条目。
class RecommendedItem {
  const RecommendedItem({
    required this.title,
    required this.brief,
    required this.url,
  });

  factory RecommendedItem.fromJson(Map<String, dynamic> json) {
    return RecommendedItem(
      title: json['title'] as String? ?? '',
      brief: json['brief'] as String? ?? '',
      url: json['url'] as String? ?? '',
    );
  }

  final String title;
  final String brief;
  final String url;

  Map<String, Object?> toJson() => <String, Object?>{
        'title': title,
        'brief': brief,
        'url': url,
      };
}

/// `/admin` 首页里除「最近更新」外的几个板块。
class HomeSections {
  const HomeSections({
    this.announcements = const [],
    this.recommendations = const [],
    this.forums = const [],
  });

  static const empty = HomeSections();

  factory HomeSections.fromJson(Map<String, dynamic> json) {
    List<Announcement> parseAnnouncements(Object? raw) {
      return <Announcement>[
        if (raw is List)
          for (final value in raw)
            if (value is Map)
              Announcement.fromJson(Map<String, dynamic>.from(value)),
      ];
    }

    List<RecommendedItem> parseItems(Object? raw) {
      return <RecommendedItem>[
        if (raw is List)
          for (final value in raw)
            if (value is Map)
              RecommendedItem.fromJson(Map<String, dynamic>.from(value)),
      ];
    }

    return HomeSections(
      announcements: parseAnnouncements(json['announcements']),
      recommendations: parseItems(json['recommendations']),
      forums: parseItems(json['forums']),
    );
  }

  final List<Announcement> announcements;
  final List<RecommendedItem> recommendations;
  final List<RecommendedItem> forums;

  bool get isEmpty =>
      announcements.isEmpty && recommendations.isEmpty && forums.isEmpty;

  bool get isNotEmpty => !isEmpty;

  Map<String, Object?> toJson() => <String, Object?>{
        'announcements': [
          for (final item in announcements) item.toJson(),
        ],
        'recommendations': [
          for (final item in recommendations) item.toJson(),
        ],
        'forums': [
          for (final item in forums) item.toJson(),
        ],
      };
}

/// 合并 WebView 结果与静态 HTML 结果：按板块优先用 [primary]，空的板块用
/// [fallback] 补齐，避免 WebView 只定位到公告时把推荐/论坛整个清空。
HomeSections mergeHomeSections(HomeSections primary, HomeSections fallback) {
  return HomeSections(
    announcements: primary.announcements.isNotEmpty
        ? primary.announcements
        : fallback.announcements,
    recommendations: primary.recommendations.isNotEmpty
        ? primary.recommendations
        : fallback.recommendations,
    forums: primary.forums.isNotEmpty ? primary.forums : fallback.forums,
  );
}

/// 从 `/admin` 页 HTML 解析公告 / 小说推荐 / 论坛推荐。
HomeSections parseHomeSections(String html) {
  final document = html_parser.parse(html);
  final announcements = <Announcement>[
    for (final m in RegExp(
      r'<a href="(/admin/announcementPage\?ann_id=\d+)"><span>([^<]*)</span>',
    ).allMatches(html))
      Announcement(
        url: m.group(1)!,
        title: _clean(m.group(2)!),
      ),
  ];

  // 论坛推荐：<a href="/admin/forum?forum_id=25"><div class="rec-title">..</div>
  //           <div class="rec-brief">..</div></a>
  final forums = <RecommendedItem>[
    for (final m in RegExp(
      r'<a href="(/admin/forum\?forum_id=\d+)">\s*<div class="rec-title">([^<]*)</div>\s*<div class="rec-brief">([\s\S]*?)</div>',
    ).allMatches(html))
      RecommendedItem(
        url: m.group(1)!,
        title: _clean(m.group(2)!),
        brief: stripHtmlText(m.group(3)!),
      ),
  ];

  List<RecommendedItem> parseBlock(String blockId) {
    final block = document.getElementById(blockId);
    if (block != null) {
      final byUrl = <String, RecommendedItem>{};
      for (final anchor in block.querySelectorAll('a[href]')) {
        final href = anchor.attributes['href'] ?? '';
        if (!href.startsWith('/admin/novelView?') &&
            !href.startsWith('/admin/forum')) {
          continue;
        }
        final titleNode = anchor.querySelector('.rec-title');
        if (titleNode == null) {
          continue;
        }
        final title = _clean(titleNode.innerHtml);
        if (title.isEmpty) {
          continue;
        }
        final briefNode = anchor.querySelector('.rec-brief');
        final brief = briefNode == null
            ? ''
            : stripHtmlText(briefNode.innerHtml);
        byUrl.putIfAbsent(
          href,
          () => RecommendedItem(url: href, title: title, brief: brief),
        );
      }
      if (byUrl.isNotEmpty) {
        return byUrl.values.toList(growable: false);
      }
    }
    // 旧页面结构的兜底。
    final window = _blockWindow(html, blockId);
    if (window.isEmpty) {
      return const [];
    }
    return [
      for (final m in RegExp(
        r'<a href="(/admin/(?:novelView\?novel_id|forum)[^"]*)"><div><span class="rec-title">([^<]*)</span>\s*<div class="rec-brief">([\s\S]*?)</div>',
      ).allMatches(window))
        RecommendedItem(
          url: m.group(1)!,
          title: _clean(m.group(2)!),
          brief: stripHtmlText(m.group(3)!),
        ),
    ];
  }

  return HomeSections(
    announcements: announcements,
    recommendations: parseBlock('recommends'),
    forums: forums,
  );
}

/// 截取 `<div id='xxx'>` 到下一个板块（下一个 `card-head`）之前的内容。
///
/// 板块内部有嵌套 div，不能简单截到第一个 `</div>`。
String _blockWindow(String html, String id) {
  final start = html.indexOf("id='$id'");
  if (start < 0) {
    return '';
  }
  final next = html.indexOf('card-head', start);
  final end = next < 0 ? html.length : next;
  return html.substring(start, end);
}

String _clean(String raw) {
  return stripHtmlText(raw.replaceAll('&nbsp;', ' '));
}

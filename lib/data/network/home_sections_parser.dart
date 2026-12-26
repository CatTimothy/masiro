import 'package:html/parser.dart' as html_parser;
import 'package:masiro/misc/html_text.dart';
import 'package:masiro/misc/url.dart';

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


/// 站点首页轮播图。
class HomeBanner {
  const HomeBanner({
    required this.imageUrl,
    required this.url,
    required this.title,
    this.aspectRatio = 0,
  });

  factory HomeBanner.fromJson(Map<String, dynamic> json) {
    return HomeBanner(
      imageUrl: json['imageUrl'] as String? ?? '',
      url: json['url'] as String? ?? '',
      title: json['title'] as String? ?? '',
      aspectRatio: (json['aspectRatio'] as num?)?.toDouble() ?? 0,
    );
  }

  final String imageUrl;
  final String url;
  final String title;

  /// 轮播容器宽高比；旧缓存或静态解析时为 0。
  final double aspectRatio;

  Map<String, Object?> toJson() => <String, Object?>{
        'imageUrl': imageUrl,
        'url': url,
        'title': title,
        'aspectRatio': aspectRatio,
      };
}

/// `/admin` 首页里除「最近更新」外的几个板块。
class HomeSections {
  const HomeSections({
    this.banners = const [],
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

    final banners = <HomeBanner>[
      if (json['banners'] is List)
        for (final value in json['banners'] as List)
          if (value is Map)
            HomeBanner.fromJson(Map<String, dynamic>.from(value)),
    ];

    return HomeSections(
      banners: banners,
      announcements: parseAnnouncements(json['announcements']),
      recommendations: parseItems(json['recommendations']),
      forums: parseItems(json['forums']),
    );
  }

  final List<HomeBanner> banners;
  final List<Announcement> announcements;
  final List<RecommendedItem> recommendations;
  final List<RecommendedItem> forums;

  bool get hasAny => !isEmpty || banners.isNotEmpty;

  bool get isEmpty =>
      announcements.isEmpty && recommendations.isEmpty && forums.isEmpty;

  bool get isNotEmpty => !isEmpty;

  Map<String, Object?> toJson() => <String, Object?>{
        'banners': [for (final item in banners) item.toJson()],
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
    banners: primary.banners.isNotEmpty ? primary.banners : fallback.banners,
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

  final banners = <HomeBanner>[];
  for (final slide in document.querySelectorAll('.swiper-slide')) {
    final image = slide.querySelector('img');
    if (image == null) {
      continue;
    }
    var imageUrl = image.attributes['data-src'] ??
        image.attributes['data-original'] ??
        image.attributes['src'] ??
        '';
    if (imageUrl.isEmpty) {
      continue;
    }
    if (imageUrl.startsWith('//')) {
      imageUrl = 'https:$imageUrl';
    } else if (!imageUrl.startsWith('http')) {
      imageUrl = '${MasiroUrl.baseUrlWithoutSlash}'
          '${imageUrl.startsWith('/') ? '' : '/'}$imageUrl';
    }
    final anchor = slide.querySelector('a[href]');
    final url = anchor?.attributes['href'] ?? '';
    final title = image.attributes['alt'] ?? anchor?.text ?? '';
    if (banners.any((item) => item.imageUrl == imageUrl)) {
      continue;
    }
    banners.add(
      HomeBanner(
        imageUrl: imageUrl,
        url: url,
        title: title.trim(),
      ),
    );
    if (banners.length >= 10) {
      break;
    }
  }

  return HomeSections(
    banners: banners,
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

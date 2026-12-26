import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/home_sections_parser.dart';

void main() {
  test('WebView 只返回公告时，推荐和论坛用静态结果补齐', () {
    const webview = HomeSections(
      announcements: <Announcement>[Announcement(title: '公告A', url: '/a')],
    );
    const staticSections = HomeSections(
      announcements: <Announcement>[Announcement(title: '公告B', url: '/b')],
      recommendations: <RecommendedItem>[
        RecommendedItem(title: '推荐', brief: '', url: '/r'),
      ],
      forums: <RecommendedItem>[
        RecommendedItem(title: '论坛', brief: '', url: '/f'),
      ],
    );

    final merged = mergeHomeSections(webview, staticSections);

    expect(merged.announcements.single.title, '公告A');
    expect(merged.recommendations.single.title, '推荐');
    expect(merged.forums.single.title, '论坛');
  });

  test('WebView 有结果时按板块优先于静态结果', () {
    const webview = HomeSections(
      announcements: <Announcement>[Announcement(title: 'WebView公告', url: '/a')],
      recommendations: <RecommendedItem>[
        RecommendedItem(title: 'WebView推荐', brief: '', url: '/r'),
      ],
      forums: <RecommendedItem>[
        RecommendedItem(title: 'WebView论坛', brief: '', url: '/f'),
      ],
    );
    const staticSections = HomeSections(
      announcements: <Announcement>[Announcement(title: '静态公告', url: '/b')],
      recommendations: <RecommendedItem>[
        RecommendedItem(title: '静态推荐', brief: '', url: '/s'),
      ],
      forums: <RecommendedItem>[
        RecommendedItem(title: '静态论坛', brief: '', url: '/t'),
      ],
    );

    final merged = mergeHomeSections(webview, staticSections);

    expect(merged.announcements.single.title, 'WebView公告');
    expect(merged.recommendations.single.title, 'WebView推荐');
    expect(merged.forums.single.title, 'WebView论坛');
  });

  test('两边都为空时保持空，不抛异常', () {
    final merged = mergeHomeSections(HomeSections.empty, HomeSections.empty);
    expect(merged.isEmpty, isTrue);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/response/recent_updates_response.dart';

void main() {
  group('RecentUpdateItem', () {
    test('decodes HTML entities in chapter content', () {
      final item = RecentUpdateItem.fromJson(<String, dynamic>{
        'id': 1,
        'title': 'Title &amp; more',
        'cover_img': 'https://example.com/cover.jpg',
        'new_up_content': '断章 EX(20&#43;).渡过深渊的人们②',
        'new_up_time': '2026-12-22 12:00:00',
        'lv_limit': 0,
        'tags': '',
      });
      expect(item.title, 'Title & more');
      expect(item.chapterContent, '断章 EX(20+).渡过深渊的人们②');
    });
  });
}

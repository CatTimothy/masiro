import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/home_sections_parser.dart';
import 'package:masiro/data/network/response/recent_updates_response.dart';
import 'package:masiro/data/repository/home_page_cache.dart';
import 'package:masiro/data/sync/sync_types.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('HomePageCacheStore', () {
    test('保存后按账号读回板块和随机推荐', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const store = HomePageCacheStore();
      const data = HomePageCacheData(
        sections: HomeSections(
          announcements: <Announcement>[
            Announcement(title: '公告', url: '/admin/announcementPage?ann_id=1'),
          ],
          recommendations: <RecommendedItem>[
            RecommendedItem(title: '推荐', brief: '简介', url: '/r'),
          ],
          forums: <RecommendedItem>[
            RecommendedItem(title: '论坛', brief: '', url: '/f'),
          ],
        ),
        randomItems: <RecentUpdateItem>[
          RecentUpdateItem(
            novelId: 7,
            title: '随机',
            coverImage: 'https://example.com/cover.jpg',
            chapterContent: '第1章',
            updatedAt: '2026-12-23',
          ),
        ],
      );

      await store.save(155185, data);
      final loaded = await store.load(155185);

      expect(loaded, isNotNull);
      expect(loaded!.sections.recommendations.single.title, '推荐');
      expect(loaded.sections.forums.single.url, '/f');
      expect(loaded.randomItems.single.novelId, 7);
      expect(loaded.randomItems.single.chapterContent, '第1章');
      expect(await store.load(999), isNull);
    });

    test('缓存损坏时按没有缓存处理', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        HomePageCacheStore.keyFor(155185): 'not-json',
      });
      final store = const HomePageCacheStore();
      expect(await store.load(155185), isNull);
    });

    test('缓存键是设备本地，不参与 WebDAV 同步', () {
      expect(
        syncCategoryForPreferenceKey(HomePageCacheStore.keyFor(155185)),
        isNull,
      );
    });
  });
}

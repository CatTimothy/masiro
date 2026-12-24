import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/favorites_page_cache.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/model/profile.dart';
import 'package:masiro/data/repository/profile_page_cache.dart';
import 'package:masiro/data/sync/sync_types.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('收藏快照按账号读写并保留字段', () async {
    SharedPreferences.setMockInitialValues({});
    const store = FavoritesPageCacheStore();
    const novel = Novel(
      id: 1,
      title: '标题',
      brief: '简介',
      rank: 2,
      coverImg: '/cover.webp',
      author: '作者',
      lastUpdated: '第 1 话',
      lastUpdatedTime: '2026-12-24 09:00:00',
      lvLimit: 3,
      tags: '标签',
      r17: true,
    );
    await store.save(7, const [novel]);
    final loaded = await store.load(7);
    expect(loaded, hasLength(1));
    expect(loaded!.single, novel);
    expect(await store.load(8), isNull);
  });

  test('更多资料快照按账号读写并保留字段', () async {
    SharedPreferences.setMockInitialValues({});
    const store = ProfilePageCacheStore();
    const profile = Profile(
      id: 7,
      name: '用户',
      level: 5,
      avatar: '/avatar.webp',
      coinCount: 12,
      fanCount: 3,
    );
    await store.save(7, profile);
    final loaded = await store.load(7);
    expect(loaded, profile);
    expect(await store.load(8), isNull);
  });

  test('收藏与资料快照不参与 WebDAV 同步', () {
    expect(isDeviceLocalPreferenceKey('favorites_page_cache_v1_7'), isTrue);
    expect(isDeviceLocalPreferenceKey('profile_page_cache_v1_7'), isTrue);
    expect(syncCategoryForPreferenceKey('favorites_page_cache_v1_7'), isNull);
    expect(syncCategoryForPreferenceKey('profile_page_cache_v1_7'), isNull);
  });
}

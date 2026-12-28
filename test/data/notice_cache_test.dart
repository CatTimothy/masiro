import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/notice_center.dart';
import 'package:masiro/data/repository/notice_badge_cache_store.dart';
import 'package:masiro/data/repository/notice_center_cache_store.dart';
import 'package:masiro/data/sync/sync_types.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('notice list cache round-trips and stays per account', () async {
    SharedPreferences.setMockInitialValues({});
    const store = NoticeCenterCacheStore();
    final item = NoticeItem(
      id: '88',
      tab: NoticeTab.reply,
      title: 'reply',
      content: 'hello',
      createdAt: DateTime.parse('2026-12-28T10:00:00Z'),
      avatar: '/a.png',
      userName: 'user',
      userId: 123,
      targetUrl: '/admin/noticeCenter',
      contextText: 'context',
      novelId: 7,
      novelTitle: 'book',
      isRead: true,
    );
    await store.save(
      7,
      NoticeTab.reply,
      NoticeCenterCacheSnapshot(
        items: [item],
        page: 2,
        hasMore: true,
        serverUnread: 3,
      ),
    );
    final loaded = await store.load(7, NoticeTab.reply);
    expect(loaded, isNotNull);
    expect(loaded!.items.single.id, '88');
    expect(loaded.items.single.isRead, isTrue);
    expect(loaded.page, 2);
    expect(loaded.hasMore, isTrue);
    expect(loaded.serverUnread, 3);
    expect(await store.load(8, NoticeTab.reply), isNull);
    expect(await store.load(7, NoticeTab.novelUpdate), isNull);
  });


  test('empty notice snapshot is still a valid cache', () async {
    SharedPreferences.setMockInitialValues({});
    const store = NoticeCenterCacheStore();
    await store.save(
      7,
      NoticeTab.system,
      const NoticeCenterCacheSnapshot(
        items: [],
        page: 1,
        hasMore: false,
        serverUnread: 0,
      ),
    );
    final loaded = await store.load(7, NoticeTab.system);
    expect(loaded, isNotNull);
    expect(loaded!.items, isEmpty);
    expect(loaded.page, 1);
    expect(loaded.hasMore, isFalse);
  });

  test('message badge cache round-trips and is per account', () async {
    SharedPreferences.setMockInitialValues({});
    const store = NoticeBadgeCacheStore();
    await store.save(7, true);
    expect(await store.load(7), isTrue);
    expect(await store.load(8), isNull);
    await store.save(7, false);
    expect(await store.load(7), isFalse);
  });

  test('message caches never enter WebDAV', () {
    for (final key in [
      'novel_notice_cache_v1_7',
      'novel_notice_backfill_v1_7',
      'notice_center_cache_v1_7_reply',
      'notice_badge_cache_v1_7',
      'notice_unread_state_v1_7_system',
    ]) {
      expect(isNoticeCachePreferenceKey(key), isTrue);
      expect(isDeviceLocalPreferenceKey(key), isTrue);
      expect(syncCategoryForPreferenceKey(key), isNull);
    }
    expect(isNoticeCachePreferenceKey('novel_detail_cover_background'), isFalse);
    expect(syncCategoryForPreferenceKey('novel_detail_cover_background'), isNotNull);
    expect(isDeviceLocalPreferenceKey('reader_eink_page_flash'), isTrue);
    expect(isLocalBackupExcludedPreferenceKey('reader_eink_page_flash'), isTrue);
    expect(
      isDeviceLocalPreferenceKey('novel_detail_cover_background_extend_top'),
      isFalse,
    );
    expect(
      isLocalBackupExcludedPreferenceKey(
        'novel_detail_cover_background_extend_top',
      ),
      isFalse,
    );
    expect(
      isDeviceLocalPreferenceKey(
        'settings_section_collapsed_v1_settings-appearance',
      ),
      isTrue,
    );
    expect(
      isLocalBackupExcludedPreferenceKey(
        'settings_section_collapsed_v1_settings-appearance',
      ),
      isTrue,
    );
    expect(isDeviceLocalPreferenceKey('update_popup_last_version'), isTrue);
    expect(isDeviceLocalPreferenceKey('update_popup_dont_remind'), isTrue);
    expect(
      isLocalBackupExcludedPreferenceKey('update_popup_last_version'),
      isTrue,
    );
    expect(
      isLocalBackupExcludedPreferenceKey('update_popup_dont_remind'),
      isTrue,
    );
  });
}

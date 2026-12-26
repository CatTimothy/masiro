import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/notice_center.dart';
import 'package:masiro/data/repository/notice_push_store.dart';
import 'package:masiro/data/sync/sync_events.dart';
import 'package:masiro/data/sync/sync_types.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('NoticePushSettingsStore', () {
    test('默认关闭，类型默认全开，15 分钟检查一次', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final settings = await const NoticePushSettingsStore().load();
      expect(settings.enabled, isFalse);
      expect(settings.novelEnabled, isTrue);
      expect(settings.systemEnabled, isTrue);
      expect(settings.replyEnabled, isTrue);
      expect(settings.allAccounts, isFalse);
      expect(settings.hideContent, isFalse);
      expect(settings.backgroundKeepalive, isFalse);
      expect(
        settings.intervalMinutes,
        NoticePushSettings.defaultIntervalMinutes,
      );
      expect(settings.anyTypeEnabled, isTrue);
    });

    test('支持 1 分钟检查间隔', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const store = NoticePushSettingsStore();
      await store.save(const NoticePushSettings(intervalMinutes: 1));
      expect((await store.load()).intervalMinutes, 1);
    });

    test('保存设置会触发应用设置同步事件', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final events = <SyncCategory>[];
      final subscription = SyncEvents.instance.changes.listen(events.add);
      await const NoticePushSettingsStore().save(
        const NoticePushSettings(enabled: true, intervalMinutes: 5),
      );
      await Future<void>.delayed(Duration.zero);
      await subscription.cancel();
      expect(events, contains(SyncCategory.appSettings));
    });

    test('保存后逐项还原，并归一化非法检查间隔', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'notice_push_interval_minutes': 45,
      });
      const store = NoticePushSettingsStore();
      expect(
        (await store.load()).intervalMinutes,
        NoticePushSettings.defaultIntervalMinutes,
      );

      const next = NoticePushSettings(
        enabled: true,
        novelEnabled: false,
        systemEnabled: true,
        replyEnabled: false,
        allAccounts: true,
        hideContent: true,
        intervalMinutes: 30,
        backgroundKeepalive: true,
      );
      await store.save(next);
      final loaded = await store.load();
      expect(loaded.enabled, isTrue);
      expect(loaded.novelEnabled, isFalse);
      expect(loaded.systemEnabled, isTrue);
      expect(loaded.replyEnabled, isFalse);
      expect(loaded.allAccounts, isTrue);
      expect(loaded.hideContent, isTrue);
      expect(loaded.intervalMinutes, 30);
      expect(loaded.backgroundKeepalive, isTrue);
    });

    test('按消息类型取开关', () {
      const settings = NoticePushSettings(
        novelEnabled: false,
        systemEnabled: false,
        replyEnabled: true,
      );
      expect(settings.typeEnabled(NoticeTab.novelUpdate), isFalse);
      expect(settings.typeEnabled(NoticeTab.system), isFalse);
      expect(settings.typeEnabled(NoticeTab.reply), isTrue);
      expect(settings.anyTypeEnabled, isTrue);
    });
  });

  group('NoticePushStateStore', () {
    test('每账号状态独立保存并保持已处理 ID 顺序', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const store = NoticePushStateStore();
      const first = NoticePushAccountState(
        novelIds: <String>['c3', 'c2', 'c1'],
        systemIds: <String>['s1'],
        replyIds: <String>['r1'],
        novelInitialized: true,
        systemInitialized: true,
        replyInitialized: true,
        systemUnread: 4,
        replyUnread: 2,
      );
      await store.save(155185, first);
      await store.save(
        2,
        const NoticePushAccountState(novelIds: <String>['other']),
      );
      final loaded = await store.load(155185);
      expect(loaded.novelIds, <String>['c3', 'c2', 'c1']);
      expect(loaded.systemIds, <String>['s1']);
      expect(loaded.replyIds, <String>['r1']);
      expect(loaded.novelInitialized, isTrue);
      expect(loaded.systemInitialized, isTrue);
      expect(loaded.replyInitialized, isTrue);
      expect(loaded.systemUnread, 4);
      expect(loaded.replyUnread, 2);
      expect((await store.load(2)).novelIds, <String>['other']);
      expect((await store.load(3)).novelIds, isEmpty);
    });

    test('损坏状态按未初始化处理', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'notice_push_state_v1_9': '{bad json',
      });
      final loaded = await const NoticePushStateStore().load(9);
      expect(loaded.novelInitialized, isFalse);
      expect(loaded.novelIds, isEmpty);
    });
  });
}

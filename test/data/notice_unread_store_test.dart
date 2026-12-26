import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/notice_center.dart';
import 'package:masiro/data/repository/notice_unread_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('系统/回复未读状态按账号和 Tab 隔离保存', () async {
    const store = NoticeUnreadStore();
    await store.save(
      7,
      NoticeTab.system,
      const NoticeUnreadState(
        unreadIds: <String>{'system-1'},
        seenIds: <String>{'system-1', 'system-2'},
        lastServerUnread: 1,
        seeded: true,
      ),
    );
    await store.save(
      7,
      NoticeTab.reply,
      const NoticeUnreadState(
        unreadIds: <String>{'88'},
        seenIds: <String>{'88'},
        lastServerUnread: 1,
        seeded: true,
      ),
    );
    final system = await store.load(7, NoticeTab.system);
    final reply = await store.load(7, NoticeTab.reply);
    final otherAccount = await store.load(8, NoticeTab.system);

    expect(system.unreadIds, <String>{'system-1'});
    expect(system.seenIds, containsAll(<String>['system-1', 'system-2']));
    expect(system.lastServerUnread, 1);
    expect(system.seeded, isTrue);
    expect(reply.unreadIds, <String>{'88'});
    expect(otherAccount.seeded, isFalse);
  });
}

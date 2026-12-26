import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/notice_center.dart';
import 'package:masiro/data/repository/novel_notice_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

NoticeItem _item(int id, {required bool read, required DateTime time}) {
  return NoticeItem(
    id: '$id',
    tab: NoticeTab.novelUpdate,
    title: '您关注的小说已更新',
    content: '内容 $id',
    createdAt: time,
    avatar: '',
    userName: '',
    userId: 0,
    targetUrl: '/admin/novelReading?cid=$id',
    contextText: '',
    novelId: 7,
    novelTitle: '测试小说',
    isRead: read,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('小说更新缓存保留已读状态并按时间排序', () async {
    final store = NovelNoticeStore.instance;
    final now = DateTime(2026, 12, 22, 1);
    await store.save(1, [
      _item(1, read: true, time: now.subtract(const Duration(days: 2))),
      _item(2, read: false, time: now),
      _item(3, read: true, time: now.subtract(const Duration(days: 1))),
    ]);

    final loaded = await store.load(1);
    expect(loaded.map((item) => item.id), ['2', '3', '1']);
    expect(loaded.first.isRead, isFalse);
    expect(loaded.last.isRead, isTrue);
    expect(await store.load(2), isEmpty);
    final empty = await store.load(2);
    expect(() => empty.add(_item(99, read: false, time: now)), returnsNormally);
  });

  test('小说更新缓存记录已回补的小说', () async {
    final store = NovelNoticeStore.instance;
    await store.saveBackfilledNovelIds(1, {7, 3});
    expect(await store.loadBackfilledNovelIds(1), {3, 7});
    expect(await store.loadBackfilledNovelIds(2), isEmpty);
  });

  test('小说更新缓存最多保留 1000 条', () async {
    final store = NovelNoticeStore.instance;
    final now = DateTime(2026, 12, 22, 1);
    await store.save(1, [
      for (var index = 1; index <= 1005; index++)
        _item(index, read: false, time: now.add(Duration(minutes: index))),
    ]);
    final loaded = await store.load(1);
    expect(loaded, hasLength(NovelNoticeStore.maxItems));
    expect(loaded.first.id, '1005');
    expect(loaded.last.id, '6');
  });
}

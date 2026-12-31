import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/history_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('打开记录：同一部作品提前，不重复', () async {
    final history = HistoryRepository();
    await history.recordNovelOpen(
      userId: 7,
      novelId: 1,
      title: 'A',
      coverUrl: 'http://a',
    );
    await history.recordNovelOpen(
      userId: 7,
      novelId: 2,
      title: 'B',
      coverUrl: 'http://b',
    );
    await history.recordNovelOpen(
      userId: 7,
      novelId: 1,
      title: 'A',
      coverUrl: 'http://a',
    );

    final entries = await history.loadOpenHistory(7);
    expect(entries.length, 2);
    expect(entries.first.novelId, 1);
    expect(entries.first.kind, OpenHistoryKind.novel);
  });

  test('旧的全局阅读历史迁移为当前账号的打开记录', () async {
    final legacy = jsonEncode(<Map<String, dynamic>>[
      <String, dynamic>{
        'novelId': 12,
        'title': '旧书',
        'coverUrl': 'http://old',
        'readAt': 1000,
      },
    ]);
    SharedPreferences.setMockInitialValues(<String, Object>{
      'reading_history': legacy,
    });

    final history = HistoryRepository();
    final entries = await history.loadOpenHistory(9);
    expect(entries.length, 1);
    expect(entries.single.novelId, 12);
    expect(entries.single.title, '旧书');
    expect(entries.single.kind, OpenHistoryKind.novel);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('reading_history'), isNull);
    expect(await history.loadOpenHistory(8), isEmpty);
  });

  test('公告打开记录按 ann_id 去重并保留公告类型', () async {
    final history = HistoryRepository();
    await history.recordAnnouncementOpen(
      userId: 3,
      announcementId: 20,
      title: '公告一',
    );
    await history.recordAnnouncementOpen(
      userId: 3,
      announcementId: 20,
      title: '公告一（更新）',
    );

    final entries = await history.loadOpenHistory(3);
    expect(entries.length, 1);
    expect(entries.single.kind, OpenHistoryKind.announcement);
    expect(entries.single.announcementId, 20);
    expect(entries.single.id, '20');
    expect(entries.single.title, '公告一（更新）');
    expect(entries.single.url, contains('ann_id=20'));
  });

  test('论坛与帖子打开记录分别保留类型', () async {
    final history = HistoryRepository();
    await history.recordForumOpen(
      userId: 3,
      forumId: 38,
      title: '香格里拉',
      coverUrl: 'https://masiro.me/cover.webp',
    );
    await history.recordPostOpen(
      userId: 3,
      forumId: 38,
      postId: 27766,
      title: '帖子一',
    );
    final entries = await history.loadOpenHistory(3);
    expect(entries, hasLength(2));
    expect(entries.first.kind, OpenHistoryKind.post);
    expect(entries.first.postId, 27766);
    expect(entries.first.forumId, 38);
    expect(entries.last.kind, OpenHistoryKind.forum);
    expect(entries.last.forumId, 38);
    expect(entries.last.coverUrl, 'https://masiro.me/cover.webp');
    expect(entries.last.url, contains('forum_id=38'));
  });

  test('帖子按 post_id 去重并保留类型', () async {
    final history = HistoryRepository();
    await history.recordWebOpen(
      userId: 3,
      url: 'https://masiro.me/admin/post?post_id=99',
      title: '帖子一',
    );
    await history.recordWebOpen(
      userId: 3,
      url: 'https://masiro.me/admin/post?post_id=99',
      title: '帖子一（更新）',
    );

    final entries = await history.loadOpenHistory(3);
    expect(entries.length, 1);
    expect(entries.single.kind, OpenHistoryKind.post);
    expect(entries.single.postId, 99);
    expect(entries.single.title, '帖子一（更新）');
  });

  test('阅读记录按作品合并，翻页和换章会更新位置', () async {
    final history = HistoryRepository();
    final first = DateTime.utc(2026, 12, 22, 10);
    await history.recordReading(
      userId: 5,
      novelId: 10,
      chapterId: 100,
      chapterTitle: '第一章',
      horizontal: true,
      page: 2,
      pageCount: 10,
      progress: 0.2,
      novelTitle: '书',
      coverUrl: 'http://cover',
      updatedAt: first,
    );
    await history.recordReading(
      userId: 5,
      novelId: 10,
      chapterId: 100,
      chapterTitle: '第一章',
      horizontal: true,
      page: 3,
      pageCount: 10,
      progress: 0.3,
      novelTitle: '',
      coverUrl: '',
      updatedAt: first.add(const Duration(minutes: 1)),
    );

    var entries = await history.loadReadingHistory(5);
    expect(entries.length, 1);
    expect(entries.single.novelTitle, '书');
    expect(entries.single.coverUrl, 'http://cover');
    expect(entries.single.page, 3);
    expect(entries.single.pageCount, 10);

    await history.recordReading(
      userId: 5,
      novelId: 10,
      chapterId: 101,
      chapterTitle: '第二章',
      horizontal: true,
      page: 1,
      pageCount: 20,
      progress: 0.05,
      novelTitle: '书',
      coverUrl: 'http://cover',
      updatedAt: first.add(const Duration(minutes: 2)),
    );
    entries = await history.loadReadingHistory(5);
    expect(entries.single.chapterId, 101);
    expect(entries.single.chapterTitle, '第二章');
    expect(entries.single.page, 1);
    expect(entries.single.pageCount, 20);
  });

  test('同一章节里还没拿到页码时，不覆盖已知页码', () async {
    final history = HistoryRepository();
    await history.recordReading(
      userId: 5,
      novelId: 10,
      chapterId: 100,
      chapterTitle: '第一章',
      horizontal: true,
      page: 7,
      pageCount: 12,
      progress: 0.5,
      novelTitle: '书',
      coverUrl: 'http://cover',
    );
    await history.recordReading(
      userId: 5,
      novelId: 10,
      chapterId: 100,
      chapterTitle: '第一章',
      horizontal: true,
      page: 0,
      pageCount: 0,
      progress: 0,
      novelTitle: '书',
      coverUrl: 'http://cover',
    );
    final entries = await history.loadReadingHistory(5);
    expect(entries.single.page, 7);
    expect(entries.single.pageCount, 12);
  });

  test('滚动模式保存进度，不写入页码', () async {
    final history = HistoryRepository();
    await history.recordReading(
      userId: 5,
      novelId: 11,
      chapterId: 200,
      chapterTitle: '滚动章',
      horizontal: false,
      progress: 0.73,
      novelTitle: '书2',
      coverUrl: 'http://cover2',
    );
    final entries = await history.loadReadingHistory(5);
    expect(entries.single.horizontal, isFalse);
    expect(entries.single.page, 0);
    expect(entries.single.progress, 0.73);
  });

  test('账号之间历史互相隔离', () async {
    final history = HistoryRepository();
    await history.recordNovelOpen(
      userId: 1,
      novelId: 1,
      title: '账号一',
      coverUrl: '',
    );
    await history.recordReading(
      userId: 1,
      novelId: 1,
      chapterId: 1,
      chapterTitle: '章',
      horizontal: true,
      novelTitle: '账号一',
      coverUrl: '',
    );

    expect(await history.loadOpenHistory(2), isEmpty);
    expect(await history.loadReadingHistory(2), isEmpty);
    expect(await history.loadOpenHistory(1), hasLength(1));
    expect(await history.loadReadingHistory(1), hasLength(1));
  });

  test('损坏的 JSON 返回空列表而不是崩溃', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'open_history_v2_1': '{bad',
      'reading_records_v2_1': '{bad',
      'novel_meta_v2_1_2': '{bad',
    });
    final history = HistoryRepository();
    expect(await history.loadOpenHistory(1), isEmpty);
    expect(await history.loadReadingHistory(1), isEmpty);
    expect(await history.loadNovelMeta(1, 2), isNull);
  });

  test('站内相对路径的封面读出来是完整网址，已存的旧记录也一样', () async {
    const relative = '/images/encode/cover-1.webp';
    const absolute = 'https://masiro.me/images/encode/cover-1.webp';
    final history = HistoryRepository();
    // 自己没有封面，靠作品信息补上。
    await history.saveNovelMeta(
      1,
      novelId: 5,
      title: '书',
      coverUrl: relative,
    );
    for (final (novelId, cover) in [
      (5, ''),
      (6, relative),
      (7, absolute),
      (8, ''),
    ]) {
      await history.recordReading(
        userId: 1,
        novelId: novelId,
        chapterId: 1,
        chapterTitle: '第一话',
        horizontal: true,
        novelTitle: '书',
        coverUrl: cover,
      );
    }
    final covers = {
      for (final entry in await history.loadReadingHistory(1))
        entry.novelId: entry.coverUrl,
    };
    expect(covers, {5: absolute, 6: absolute, 7: absolute, 8: ''});
  });
}

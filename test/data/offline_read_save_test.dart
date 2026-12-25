import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/volume.dart';
import 'package:masiro/misc/offline_download.dart';

ChapterDetail _detail(
  int id, {
  String text = '正文',
  PaymentInfo? paymentInfo,
  bool levelLimited = false,
}) {
  Chapter chapter(int id) => Chapter(
        id: id,
        novelId: 1,
        volumeId: 1,
        title: '第$id话',
        limitLv: 0,
        cost: 0,
        createdTime: DateTime(2026),
        updatedTime: DateTime(2026),
      );
  return ChapterDetail(
    chapterId: id,
    title: '第$id话',
    content: ChapterContent(elements: [TextContent(text: text)]),
    textContent: text,
    csrfToken: '',
    volumes: [
      Volume(
        id: 1,
        title: '卷一',
        chapters: [for (var i = 1; i <= 5; i++) chapter(i)],
      ),
    ],
    paymentInfo: paymentInfo,
    levelLimited: levelLimited,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final manager = OfflineDownloadManager.instance;
  late Directory support;

  setUpAll(() async {
    support = await Directory.systemTemp.createTemp('masiro_offline_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => support.path,
    );
  });
  tearDown(() => manager.clearAll());
  tearDownAll(() => support.delete(recursive: true));

  var metaLoads = 0;
  Future<void> save(ChapterDetail detail) => manager.saveReadChapter(
        novelId: 1,
        detail: detail,
        loadMeta: () async {
          metaLoads++;
          return (title: '书名', coverUrl: '');
        },
      );

  test('读过的章节存成离线章节，按目录排序且只建一个任务', () async {
    metaLoads = 0;
    await Future.wait([save(_detail(3)), save(_detail(1))]);

    final task = manager.taskForNovel(1)!;
    expect(manager.tasks, hasLength(1));
    expect(metaLoads, 1);
    expect(task.title, '书名');
    expect(task.chapterIds, [1, 3]);
    expect(task.status, OfflineDownloadStatus.completed);
    expect(manager.isAutoSaved(1, 3), isTrue);

    final saved = (await manager.readChapter(1, 3))!;
    expect(saved.textContent, '正文');
    expect(saved.volumes.single.chapters, hasLength(5));
    // 重启后仍记得是自动保存的。
    final json = jsonDecode(jsonEncode(task.toJson())) as Map<String, dynamic>;
    expect(OfflineDownloadTask.fromJson(json).autoChapterIds, {1, 3});
  });

  test('作者修订后重读会更新离线内容', () async {
    await save(_detail(2));
    await save(_detail(2, text: '修订'));
    expect((await manager.readChapter(1, 2))!.textContent, '修订');
    expect(manager.taskForNovel(1)!.chapterIds, [2]);
  });

  test('付费墙、等级限制不保存', () async {
    await save(
      _detail(
        1,
        paymentInfo: const PaymentInfo(cost: 1, type: 1, chapterId: 1),
      ),
    );
    await save(_detail(2, levelLimited: true));
    expect(manager.tasks, isEmpty);
    expect(await manager.readChapter(1, 1), isNull);
  });

  test('手动下载的章节不会被阅读覆盖', () async {
    await save(_detail(1));
    manager.taskForNovel(1)!.autoChapterIds.remove(1);
    await save(_detail(1, text: '新内容'));
    expect((await manager.readChapter(1, 1))!.textContent, '正文');
    expect(manager.isAutoSaved(1, 1), isFalse);
  });

  test('封面是相对路径或完整网址都能用', () async {
    for (final cover in ['/a.jpg', 'https://masiro.me/a.jpg']) {
      await manager.saveReadChapter(
        novelId: 1,
        detail: _detail(1),
        loadMeta: () async => (title: '书名', coverUrl: cover),
      );
      expect(manager.taskForNovel(1)!.coverUrl, 'https://masiro.me/a.jpg');
      await manager.clearAll();
    }
  });

  test('删除下载后不再残留，重读会重新保存', () async {
    await save(_detail(1));
    await manager.deleteTask(1);
    expect(await manager.readChapter(1, 1), isNull);
    await save(_detail(1));
    expect(manager.taskForNovel(1)!.completedChapterIds, {1});
  });
}

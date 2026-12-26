import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';
import 'package:masiro/data/repository/model/volume.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/offline_download.dart';
import 'package:masiro/ui/screens/novel/download_chapter_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final manager = OfflineDownloadManager.instance;
  late Directory support;

  setUpAll(() async {
    support = await Directory.systemTemp.createTemp('masiro_sheet_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => support.path,
    );
  });
  tearDownAll(() => support.delete(recursive: true));

  final volumes = [
    Volume(
      id: 1,
      title: '卷一',
      chapters: [
        for (var id = 1; id <= 3; id++)
          Chapter(
            id: id,
            novelId: 1,
            volumeId: 1,
            title: '第$id话',
            limitLv: 0,
            cost: 0,
            createdTime: DateTime(2026),
            updatedTime: DateTime(2026),
          ),
      ],
    ),
  ];

  Future<void> save(int id) => manager.saveReadChapter(
        novelId: 1,
        detail: ChapterDetail(
          chapterId: id,
          title: '第$id话',
          content: ChapterContent(elements: [TextContent(text: '正文')]),
          textContent: '正文',
          csrfToken: '',
          volumes: volumes,
          paymentInfo: null,
        ),
        loadMeta: () async => (title: '书名', coverUrl: ''),
      );

  testWidgets('已下载的章节在右侧标出，打开期间下完的也会更新', (tester) async {
    await tester.runAsync(() => save(2));
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: DownloadChapterSheet(
            novelId: 1,
            novel: NovelDetail(
              volumes: volumes,
              lastReadChapterId: 0,
              header: const NovelDetailHeader(
                title: '书名',
                author: '',
                translators: [],
                status: '',
                originalBook: '',
                brief: '',
                isFavorite: false,
                csrfToken: '',
                coverImg: '',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    Finder labelOf(String title) => find.descendant(
          of: find.widgetWithText(CheckboxListTile, title),
          matching: find.text('已下载'),
        );
    expect(labelOf('第2话'), findsOneWidget);
    expect(find.text('已下载'), findsOneWidget);
    expect(
      tester.getTopLeft(labelOf('第2话')).dx,
      greaterThan(tester.getTopRight(find.text('第2话')).dx),
    );

    await tester.runAsync(() => save(3));
    await tester.pump();
    expect(labelOf('第3话'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

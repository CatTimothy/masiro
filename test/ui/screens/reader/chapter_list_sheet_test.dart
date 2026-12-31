import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/volume.dart';
import 'package:masiro/ui/screens/reader/chapter_list_sheet.dart';

void main() {
  Volume volume(int id, int chapters) => Volume(
        id: id,
        title: '第$id卷',
        chapters: [
          for (var i = 1; i <= chapters; i++)
            Chapter(
              id: id * 100 + i,
              novelId: 1,
              volumeId: id,
              title: '$id-$i 话',
              limitLv: 0,
              cost: 0,
              createdTime: DateTime(2026),
              updatedTime: DateTime(2026),
            ),
        ],
      );

  testWidgets('按卷分组，默认展开；点卷名收起，点章节返回 id', (tester) async {
    int? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              picked = await showModalBottomSheet<int>(
                context: context,
                builder: (_) => ChapterListSheet(
                  volumes: [volume(1, 2), volume(2, 2)],
                  currentChapterId: 101,
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('第1卷'), findsOneWidget);
    expect(find.text('1-1 话'), findsOneWidget);
    expect(find.text('2-2 话'), findsOneWidget);

    await tester.tap(find.text('第1卷'));
    await tester.pump();
    expect(find.text('1-1 话'), findsNothing);
    expect(find.text('2-1 话'), findsOneWidget);
    await tester.tap(find.text('第1卷'));
    await tester.pump();
    expect(find.text('1-1 话'), findsOneWidget);

    await tester.tap(find.text('2-1 话'));
    await tester.pumpAndSettle();
    expect(picked, 201);
  });

  testWidgets('打开时滚到当前章节', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: ChapterListSheet(
            volumes: [volume(1, 50), volume(2, 50)],
            currentChapterId: 230,
          ),
        ),
      ),
    );
    expect(find.text('2-30 话'), findsOneWidget);
  });
}

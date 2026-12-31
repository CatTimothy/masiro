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
    await tester.pumpAndSettle();
    expect(find.text('1-1 话'), findsNothing);
    expect(find.text('2-1 话'), findsOneWidget);
    await tester.tap(find.text('第1卷'));
    await tester.pumpAndSettle();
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

  testWidgets('收起、展开平时有动画，无动画模式直接到位', (tester) async {
    for (final reduceMotion in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(800, 600),
              disableAnimations: reduceMotion,
            ),
            child: Material(
              child: ChapterListSheet(
                key: ValueKey(reduceMotion),
                volumes: [volume(1, 5), volume(2, 1)],
                currentChapterId: 101,
              ),
            ),
          ),
        ),
      );
      final second = find.text('第2卷');
      final expanded = tester.getTopLeft(second).dy;
      await tester.tap(find.text('第1卷'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final middle = tester.getTopLeft(second).dy;
      await tester.pumpAndSettle();
      final collapsed = tester.getTopLeft(second).dy;
      expect(collapsed, expanded - 5 * 48);
      expect(middle, reduceMotion ? collapsed : greaterThan(collapsed));
      expect(middle, lessThan(expanded));
      expect(find.text('1-1 话'), findsNothing);
      await tester.tap(find.text('第1卷'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(second).dy, expanded);
    }
  });

  testWidgets('几百章的卷收起、展开时只构建看得到的行', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: ChapterListSheet(
            volumes: [volume(1, 500), volume(2, 1)],
            currentChapterId: 101,
          ),
        ),
      ),
    );
    for (final visible in [findsNothing, findsOneWidget]) {
      await tester.tap(find.text('第1卷'));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(find.byType(ListTile).evaluate().length, lessThan(100));
      }
      await tester.pumpAndSettle();
      expect(find.text('1-1 话'), visible);
    }
  });
}

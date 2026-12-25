import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/ui/widgets/novel_summary_card.dart';

void main() {
  testWidgets('首页推荐卡片：没有封面时用占位图，内容不溢出', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 340,
              height: 120,
              child: NovelSummaryCard(
                title: '推荐作品',
                coverImage: '',
                author: '作者',
                brief: '很长的简介' * 30,
                titleMaxLines: 1,
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('推荐作品'), findsOneWidget);
    expect(find.text('作者'), findsOneWidget);
    expect(find.byIcon(Icons.menu_book_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

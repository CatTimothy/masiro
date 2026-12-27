import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/ui/screens/search/search_bar_filters.dart';

void main() {
  Future<void> pump(WidgetTester tester, double width) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: const SearchBarFilters(
                text: '搜索',
                labels: ['原创', '连载中', '异世界'],
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('放得下时显示全部筛选项', (tester) async {
    await pump(tester, 700);
    expect(find.text('原创'), findsOneWidget);
    expect(find.text('连载中'), findsOneWidget);
    expect(find.text('异世界'), findsOneWidget);
    expect(find.textContaining('+'), findsNothing);
    // 筛选项靠右：最后一项贴着右边缘（只剩 8 的内边距）。
    final bar = tester.getRect(find.byType(SearchBarFilters));
    expect(tester.getRect(find.text('异世界')).right, bar.right - 8);
  });

  testWidgets('放不下的收成 +N，且不溢出', (tester) async {
    await pump(tester, 140);
    expect(find.text('原创'), findsOneWidget);
    expect(find.text('+2'), findsOneWidget);
    expect(find.text('异世界'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('空间太小时只显示关键词', (tester) async {
    await pump(tester, 50);
    expect(find.text('搜索'), findsOneWidget);
    expect(find.text('原创'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

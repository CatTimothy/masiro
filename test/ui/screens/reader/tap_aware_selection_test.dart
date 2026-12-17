import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/ui/screens/reader/reader_screen.dart';

void main() {
  testWidgets('长按选词后松手，不会立刻清掉选区', (tester) async {
    final selectionChanges = <bool>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TapAwareSelection(
            onTap: () {},
            onSelectionChanged: selectionChanges.add,
            child: const Align(
              alignment: Alignment.topLeft,
              child: Text('长按选择这段文字'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.longPress(find.text('长按选择这段文字'));
    await tester.pumpAndSettle();

    expect(selectionChanges, contains(true));
    expect(
      selectionChanges.last,
      isTrue,
      reason: '长按产生选区后，抬手（pointer up）不能当成普通点击把选区清掉',
    );
  });
}

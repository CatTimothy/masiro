import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/ui/screens/reader/reader_progress.dart';

void main() {
  for (final dotCount in [0, 1, 2, 32]) {
    testWidgets('$dotCount 个圆点时能正常绘制', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: ReaderProgressBar(
              ratio: 0,
              dotCount: dotCount,
              onChanged: (_) {},
              onChangeEnd: (_) {},
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/ui/screens/reader/image_tap_target.dart';

void main() {
  testWidgets('子组件不参与命中时，图片点击监听仍能收到点击', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 80,
            height: 80,
            child: ImageTapTarget(
              onTap: () => taps++,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(ImageTapTarget));
    await tester.pump();
    expect(taps, 1);
  });
}

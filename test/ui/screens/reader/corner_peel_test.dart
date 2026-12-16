import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/ui/screens/reader/corner_peel.dart';

void main() {
  group('CornerFoldGeometry', () {
    test('no fold when pointer equals anchor', () {
      final geometry = CornerFoldGeometry(
        slotSize: const Size(200, 300),
        anchor: const Offset(200, 300),
        pointer: const Offset(200, 300),
      );
      expect(geometry.hasFold, isFalse);
    });

    test('reflection maps the lifted corner to the fold target', () {
      final geometry = CornerFoldGeometry(
        slotSize: const Size(200, 300),
        anchor: const Offset(200, 300),
        pointer: Offset.zero,
      );
      final reflected = MatrixUtils.transformPoint(
        geometry.reflectionMatrix,
        const Offset(200, 300),
      );
      expect(reflected.dx, closeTo(0, 0.001));
      expect(reflected.dy, closeTo(0, 0.001));
      expect(geometry.foldedPolygon.contains(const Offset(190, 290)), isTrue);
      expect(geometry.unfoldedRegion.contains(const Offset(10, 10)), isTrue);
    });

    test('pushes the fold past the page at full progress', () {
      final geometry = CornerFoldGeometry(
        slotSize: const Size(200, 300),
        anchor: const Offset(200, 300),
        pointer: const Offset(-200, -300),
      );
      final reflected = MatrixUtils.transformPoint(
        geometry.reflectionMatrix,
        const Offset(200, 300),
      );
      expect(reflected.dx, closeTo(-200, 0.001));
      expect(reflected.dy, closeTo(-300, 0.001));
    });
  });

  testWidgets('overlay paints during a drag without exceptions', (tester) async {
    final controller = PageController();
    final pointer = ValueNotifier<Offset?>(Offset.zero);
    addTearDown(controller.dispose);
    addTearDown(pointer.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 400,
              height: 600,
              child: Stack(
                children: [
                  PageView.builder(
                    controller: controller,
                    itemCount: 2,
                    itemBuilder: (context, index) => ColoredBox(
                      color: index == 0
                          ? const Color(0xFFEEEEEE)
                          : const Color(0xFFCCCCCC),
                    ),
                  ),
                  CornerPeelOverlay(
                    controller: controller,
                    pageCount: 2,
                    pageBuilder: (index) => ColoredBox(
                      color: index == 0
                          ? const Color(0xFFEEEEEE)
                          : const Color(0xFFCCCCCC),
                    ),
                    rtl: false,
                    size: const Size(400, 600),
                    paperColor: const Color(0xFFF2E6CD),
                    pointerDown: pointer,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PageView)),
    );
    await gesture.moveBy(const Offset(-120, 0));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint &&
            widget.painter is CornerFoldShadowPainter,
      ),
      findsOneWidget,
    );

    await gesture.cancel();
    await tester.pumpAndSettle();
  });
}

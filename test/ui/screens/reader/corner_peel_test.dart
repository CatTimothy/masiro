import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/ui/screens/reader/corner_peel.dart';

void main() {
  group('CornerCurlGeometry', () {
    test('no fold when pointer equals anchor', () {
      final geometry = CornerCurlGeometry(
        slotSize: const Size(200, 300),
        anchor: const Offset(200, 300),
        pointer: const Offset(200, 300),
        curlProgress: 0.5,
        paperColor: const Color(0xFFF2E6CD),
        opacity: 1,
      );
      expect(geometry.hasFold, isFalse);
    });

    test('keeps the pointer side flat and builds a 3D corner mesh', () {
      final geometry = CornerCurlGeometry(
        slotSize: const Size(200, 300),
        anchor: const Offset(200, 300),
        pointer: Offset.zero,
        curlProgress: 0.5,
        paperColor: const Color(0xFFF2E6CD),
        opacity: 1,
      );
      expect(geometry.hasFold, isTrue);
      expect(geometry.flatRegion.contains(const Offset(10, 10)), isTrue);
      expect(geometry.flatRegion.contains(const Offset(190, 290)), isFalse);
      expect(geometry.meshPositions, isNotEmpty);
      expect(geometry.meshPositions.length % 3, 0);
      expect(geometry.meshColors.length, geometry.meshPositions.length);
      expect(geometry.meshBackColors.length, geometry.meshPositions.length);
      expect(geometry.meshBackShades.length, geometry.meshPositions.length);
      expect(geometry.meshFaces.length * 3, geometry.meshPositions.length);
      expect(geometry.meshFaces, isNot(contains(true)));
      expect(geometry.meshFaces, contains(false));
    });

  });

  testWidgets('overlay paints a 3D mesh during a drag without exceptions',
      (tester) async {
    final controller = PageController();
    final pointerDown = ValueNotifier<Offset?>(
      const Offset(400, 600),
    );
    final pointerPosition = ValueNotifier<Offset?>(
      const Offset(400, 600),
    );
    addTearDown(controller.dispose);
    addTearDown(pointerDown.dispose);
    addTearDown(pointerPosition.dispose);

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
                    pointerDown: pointerDown,
                    pointerPosition: pointerPosition,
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
    pointerPosition.value = const Offset(280, 600);
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint &&
            widget.painter is CornerCurlMeshPainter,
      ),
      findsOneWidget,
    );

    await gesture.cancel();
    await tester.pumpAndSettle();
  });
}

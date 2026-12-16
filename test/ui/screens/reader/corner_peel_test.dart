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
        pointer: const Offset(0, 0),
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
}

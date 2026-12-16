import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Paints [image] stretched over the canvas: a captured page as a still layer
/// under or over a [PageTurnAnimation].
///
/// ```dart
/// Stack(
///   children: [
///     // Static background layer
///     CustomPaint(
///       painter: StaticImagePainter(image: backgroundImage),
///       size: Size.infinite,
///     ),
///     // Animated page turn layer
///     PageTurnAnimation(
///       image: foregroundImage,
///       animation: controller,
///       direction: PageTurnDirection.forward,
///     ),
///   ],
/// )
/// ```
class StaticImagePainter extends CustomPainter {
  /// Creates a painter of [image].
  const StaticImagePainter({required this.image});

  /// The image, stretched over the canvas. An empty canvas paints nothing.
  final ui.Image image;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final paint = Paint()
      ..isAntiAlias = true
      ..filterQuality = FilterQuality.medium;

    final src = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final dst = Rect.fromLTWH(0, 0, size.width, size.height);

    canvas.drawImageRect(image, src, dst, paint);
  }

  @override
  bool shouldRepaint(StaticImagePainter oldDelegate) {
    return oldDelegate.image != image;
  }
}

import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'page_turn_direction.dart';
import 'page_turn_edge.dart';
import 'page_turn_inputs.dart';
import 'page_turn_painter.dart';
import 'page_turn_style.dart';

/// Draws one page turn of [image], driven by [animation].
///
/// The page turns over [edge] from flat onto the surface at
/// [completionAngle], with [backImage] or the style's background colour on
/// its back. It is drawn over what lies under the widget, so put the content
/// it turns away from, or comes back over, under it in a [Stack]:
///
/// ```dart
/// Stack(
///   children: [
///     Positioned.fill(child: nextPage),
///     PageTurnAnimation(
///       image: currentPageImage,
///       animation: controller,
///       direction: PageTurnDirection.forward,
///     ),
///   ],
/// )
/// ```
///
/// As it turns, the page is drawn outside the widget's box: past the hinge
/// and past its sides, further where it leans, and a little past its free
/// edge. Wrap the widget in a [ClipRect] to keep the page inside.
///
/// See also:
///
/// * [PageTurnView], a view of pages drawn with this page turn, which
///   captures its pages and drives its turns itself.
/// * [PageTurnDragProgress], which turns a drag into this turn's progress.
class PageTurnAnimation extends StatelessWidget {
  /// Creates a page turn of [image] driven by [animation].
  ///
  /// Building the widget throws an [ArgumentError] if [completionAngle],
  /// [fingerStart], [fingerAcross] or [leanAngle] is outside its range
  /// ([PageTurnInputs]), or a setting of [style] is outside its range.
  const PageTurnAnimation({
    required this.image,
    required this.animation,
    required this.direction,
    this.edge = PageTurnEdge.top,
    this.backImage,
    this.completionAngle = PageTurnInputs.standardCompletionAngle,
    this.fingerStart = PageTurnInputs.standardFingerStart,
    this.fingerAcross = PageTurnInputs.standardFingerAcross,
    this.leanAngle = PageTurnInputs.standardLeanAngle,
    this.style = const PageTurnStyle(),
    super.key,
  });

  /// The page's front, stretched over the widget's box: typically captured
  /// from a widget with [RenderRepaintBoundary.toImage], at the pixel ratio
  /// it is shown at.
  final ui.Image image;

  /// {@template page_turn_animation.backImage}
  /// The image on the back of the page, seen wherever the page's back faces
  /// the viewer as it turns. It is stretched over the page like the front
  /// image and reads correctly once the page has turned 180°, lying beside
  /// the stack: in a book, for instance, the back of a right-hand page is the
  /// next left-hand page. In either [direction], it is the back of the page
  /// that turns. Each image supplies the coverage of the side it paints,
  /// including the shadow of that side. For a sheet with the same shape on
  /// both sides, use images with matching alpha coverage mirrored over the
  /// hinge.
  ///
  /// When null, the back is the plain [PageTurnStyle.backgroundColor] in the
  /// outline of the front image: see-through where that image is.
  /// {@endtemplate}
  final ui.Image? backImage;

  /// The turn's progress, from 0 to 1; a value outside that range is drawn
  /// as 0 or 1, and one that is not a number as 1.
  ///
  /// For a forward turn, the page lies flat at 0, and at 1 it has turned over
  /// the hinge onto the surface at [completionAngle], its lean eased out
  /// ([leanAngle]): lying on that surface where it is seen beside the stack,
  /// as at 180, and just gone out of sight where it is behind the stack, as
  /// at 360. A backward turn is the same turn from its end back to its start,
  /// so the page comes into sight as it starts.
  final Animation<double> animation;

  /// Whether the page turns away from view ([PageTurnDirection.forward]) or
  /// into view ([PageTurnDirection.backward]).
  final PageTurnDirection direction;

  /// The edge the page turns over. Defaults to [PageTurnEdge.top].
  final PageTurnEdge edge;

  /// {@template page_turn_animation.completionAngle}
  /// The angle, in degrees, of the surface the turned page lies down on,
  /// measured around the hinge from the page's place on the stack, from
  /// [PageTurnInputs.minCompletionAngle] (180) to
  /// [PageTurnInputs.maxCompletionAngle] (360) inclusive:
  /// - 180: flat on the desk beside the stack
  /// - 225: a surface sloping down at 45 degrees on the far side
  /// - 270: straight down past the hinge
  /// - 360: flat on the back of the stack
  ///
  /// Short of 360, the part nearest the hinge lands first and the far part of
  /// the page curls back the other way and lands last, the more so the
  /// smaller the angle and the higher the style's curl intensity.
  ///
  /// Defaults to [PageTurnInputs.standardCompletionAngle] (360).
  /// {@endtemplate}
  final double completionAngle;

  /// {@template page_turn_animation.fingerStart}
  /// The finger start: where on the page the turn starts, as a share of the
  /// page's length from the free edge, from [PageTurnInputs.minFingerStart]
  /// (0, the free edge) to [PageTurnInputs.maxFingerStart] (0.9, near the
  /// hinge).
  ///
  /// From further in than the free edge, the finger first pushes the page
  /// toward the hinge into an arch. The page then lifts off, within the first
  /// fifth of the turn, and turns over the hinge as the arch opens, ending as
  /// the turn from the free edge does. The nearer the finger is to the hinge,
  /// the smaller the arch, and toward 0 the push fades out.
  ///
  /// Defaults to [PageTurnInputs.standardFingerStart] (0).
  /// {@endtemplate}
  final double fingerStart;

  /// {@template page_turn_animation.fingerAcross}
  /// The finger across: a place across the page, along the hinge, as a share
  /// of the hinge's length from its start: [PageTurnInputs.minFingerAcross]
  /// (0) is the hinge's start, the top of the page for a left or right hinge
  /// and its left for a top or bottom one, up to
  /// [PageTurnInputs.maxFingerAcross] (1) at the hinge's far end.
  ///
  /// With the finger start, it is the spot the finger pressed. With a
  /// [leanAngle] of 0 the turn is the same wherever across the page that is.
  ///
  /// Defaults to [PageTurnInputs.standardFingerAcross] (0.5).
  /// {@endtemplate}
  final double fingerAcross;

  /// {@template page_turn_animation.leanAngle}
  /// The lean angle: the angle, in degrees, of the pull from straight toward
  /// the hinge, from [PageTurnInputs.minLeanAngle] (-90) to
  /// [PageTurnInputs.maxLeanAngle] (90) inclusive:
  /// - 0: straight toward the hinge
  /// - positive: toward the hinge's far end as well, down the page for a left
  ///   or right hinge and right for a top or bottom one; 90 is along the
  ///   hinge
  /// - negative: toward the hinge's start as well
  ///
  /// At 0 the page turns as one piece, the same all along the hinge, and so it
  /// does at less than 1e-4 from 0. A leaned page turns about lines that fan
  /// out from along the hinge to the line through the pressed spot
  /// ([fingerStart], [fingerAcross]) square to the pull, so the paper never
  /// stretches. Where the turn ends behind the stack, the lean eases out over
  /// its last 30%, so the page ends as a straight turn does, just hidden.
  ///
  /// Defaults to [PageTurnInputs.standardLeanAngle] (0).
  /// {@endtemplate}
  final double leanAngle;

  /// How the page is drawn: the colour of its back, how tightly it curls and
  /// its shadows. Defaults to [PageTurnStyle.defaults].
  final PageTurnStyle style;

  @override
  Widget build(BuildContext context) {
    // The heights the page's shadow is blurred at and the paints it is drawn
    // with, got once here for all the frames the builder below builds.
    final shadowBlurs = PageTurnShadowBlurs.of(style);
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        return CustomPaint(
          painter: PageTurnPainter(
            image: image,
            backImage: backImage,
            progress: animation.value,
            direction: direction,
            edge: edge,
            completionAngle: completionAngle,
            fingerStart: fingerStart,
            fingerAcross: fingerAcross,
            leanAngle: leanAngle,
            style: style,
            shadowBlurs: shadowBlurs,
          ),
          size: Size.infinite,
        );
      },
    );
  }
}

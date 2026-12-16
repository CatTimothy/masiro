part of '../page_turn_painter.dart';

/// The lamp the page's shadow and shading come from: a light along the
/// hinge, [height] page lengths above it. Its light reaches a point only
/// within the point's row, the plane square to the hinge, so everything here
/// is in that plane: y along the stack away from the hinge and z up, in page
/// lengths. The page never reaches it: PageTurnStyle.lampDistanceFromPage is
/// more than 1.
class PageTurnLamp {
  /// Creates the lamp [height] page lengths over the hinge.
  const PageTurnLamp({required this.height});

  /// The lamp's height over the hinge, in page lengths.
  final double height;

  /// How much light a surface at ([qy], [qz]) facing ([nx], [nz]) gets from
  /// the lamp, as a share of what flat paper at the same place gets: from 0
  /// (turned away) to 1.
  double facing(double qy, double qz, double nx, double nz) {
    final rise = height - qz;
    return ((nz * rise - nx * qy) / rise).clamp(0.0, 1.0);
  }

  /// How far from the hinge the shadow of the point ([qy], [qz]) falls on the
  /// surface running the unit way ([ey], [ez]) from the hinge: where the
  /// lamp's line through the point meets it. Every such line meets the
  /// stack's top; one meets a surface sloping down beyond the hinge only if it
  /// runs down more steeply.
  double fall(double qy, double qz, double ey, double ez) =>
      height * qy / (ey * (height - qz) + ez * qy);
}

/// Where the camera over the page's centre sees a point on a canvas: the
/// page [pageLength] logical pixels long and [width] page lengths across,
/// its length running down the canvas if [isVerticalAxis] and from the far
/// side if [flipOrigin].
final class _Camera {
  /// The camera over a page filling a canvas of [size] with its hinge at
  /// [edge]: the page's length runs away from the hinge, from the far side of
  /// the canvas for the bottom and right edges. A page leaned toward the
  /// hinge's start ([leanAngle]) is seen [mirrored].
  _Camera(Size size, PageTurnEdge edge, double leanAngle)
    : isVerticalAxis = edge.isVerticalAxis,
      mirrored = leanAngle <= -PageTurnConstants.leastLeanAngle,
      flipOrigin = edge.requiresCoordinateFlip,
      pageLength = edge.isVerticalAxis ? size.height : size.width,
      width = edge.isVerticalAxis
          ? size.width / size.height
          : size.height / size.width;

  final double pageLength, width;
  final bool isVerticalAxis, flipOrigin;

  /// Whether the page is seen mirrored across its middle, its hinge's start
  /// at the far end: a page leaned toward the hinge's start is worked out as
  /// one leaned toward its far end, whose slice lines fan from at or before
  /// the hinge's start, where a fan point a hair before it keeps its place.
  final bool mirrored;

  /// The [cut] (a, b, c) on the canvas as the plane through the camera it is
  /// seen along, (cx, cy, cz, c'): a point (x, y, z) seen at (X, Y) is on the
  /// side the cut keeps where cx·x + cy·y + cz·z + c' is at least 0. That is
  /// (a·X + b·Y + c)·(D − z), straight in x, y and z, as D − z is the
  /// camera's depth over the point, which is above 0 for all paper.
  (double, double, double, double) planeOf(PageTurnCut cut) {
    final (a, b, c) = cut;
    double at(double x, double y, double z) {
      final (seenX, seenY) = seen(x, y, z);
      return (a * seenX + b * seenY + c) *
          (PageTurnConstants.cameraDistance - z);
    }

    final origin = at(0, 0, 0);
    return (
      at(1, 0, 0) - origin,
      at(0, 1, 0) - origin,
      at(0, 0, 1) - origin,
      origin,
    );
  }

  /// Where the camera sees the point ([x], [y], [z]) on the canvas: along the
  /// page from its seen place, across it scaled about the page's middle.
  (double, double) seen(double x, double y, double z) {
    final scale = PageTurnPainter._seenScale(z);
    final along = PageTurnPainter._seenAlong(y, scale) * pageLength;
    final fromMiddle = mirrored ? width / 2 - x : x - width / 2;
    final across = (width / 2 + fromMiddle * scale) * pageLength;
    final canvasAlong = flipOrigin ? pageLength - along : along;
    return isVerticalAxis ? (across, canvasAlong) : (canvasAlong, across);
  }
}

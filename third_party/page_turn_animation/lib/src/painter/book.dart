part of '../page_turn_painter.dart';

/// What the stack's top hides of paper turned more than half a turn: the
/// paper at or below the top that the camera sees within the original page,
/// inside each of [planes] (the top, and the planes through the camera and
/// the original page's edges).
///
/// The paper's triangles meet at shared corners ([_SliceMesh]), and still do
/// where the book hides part of them: a triangle the book cuts ([cuts]) is
/// cut along each plane in turn and its hidden parts left out
/// ([partsOutside]); a corner on an edge is worked out from the edge's ends
/// alone, so every triangle on the edge gets the same one ([addPointsOn]); and
/// every other triangle with such an edge takes those corners, drawn fanned
/// from its middle.
final class _Book {
  /// The book under a page [width] page lengths across.
  ///
  /// Seen at along (camera at D over cameraAlong): along·(D − z) =
  /// cameraAlong·(D − z) + (y − cameraAlong)·D, and likewise across about
  /// the page's middle; D − z is above 0 for all paper.
  _Book(double width)
    : planes = [
        (0, 0, -1, 0),
        (0, _depth, -_along, 0),
        (0, -_depth, -(1 - _along), _depth),
        (_depth, 0, -width / 2, 0),
        (-_depth, 0, -width / 2, _depth * width),
      ];

  static const _depth = PageTurnConstants.cameraDistance;
  static const _along = PageTurnConstants.cameraAlong;

  /// The planes, each (cx, cy, cz, c), with a point (x, y, z) on its inner
  /// side where cx·x + cy·y + cz·z + c is at least 0: at or below the stack's
  /// top, then seen past the hinge, short of the free edge, and within the
  /// page's two sides.
  final List<(double, double, double, double)> planes;

  /// Working space for an edge cut along the planes ([addPointsOn]).
  final _edge = PageTurnPolygon();
  final _edgeCut = PageTurnPolygon();

  /// Which planes the point ([x], [y], [z]) is outside of, one bit a plane
  /// in [planes]' order, and, in the bits above those, which it is inside of,
  /// not on: cx·x + cy·y + cz·z + c below 0 and above 0. Of points together,
  /// their sides joined bit by bit.
  int sides(double x, double y, double z) {
    var bits = 0;
    for (var j = 0; j < planes.length; j++) {
      final over = _over(planes[j], x, y, z);
      if (over < 0) bits |= 1 << j;
      if (over > 0) bits |= 1 << (planes.length + j);
    }
    return bits;
  }

  /// Whether the book hides all of a convex polygon whose corners are on the
  /// [sides] of its planes: no corner is outside any of them.
  bool hides(int sides) => sides & (1 << planes.length) - 1 == 0;

  /// Whether the book hides all of the page [slices] lays at a lean angle of 0,
  /// turned by [directions], by the rule [PageTurnPainter.paint] leaves a
  /// slice out by: turned more than half a turn and all hidden ([hides]). A
  /// strip is flat and the planes bound a convex space, so it is hidden where
  /// its corners are.
  bool hidesAll(LeanSlices slices, Float64List directions) {
    if (!directions.every((direction) => direction > math.pi)) return false;
    for (var k = 0; k <= slices.n; k++) {
      for (final across in [0.0, slices.width]) {
        final (x, y, z) = slices.position(across, k / slices.n);
        if (!hides(sides(x, y, z))) return false;
      }
    }
    return true;
  }

  /// Whether the book may hide part, but not all, of a convex polygon whose
  /// corners are on the [sides] of its planes: some corner is outside a
  /// plane, so not all of it is hidden, and some corner is inside every plane
  /// one is outside, as a plane with none inside it would show all of it.
  bool cuts(int sides) {
    final outside = sides & (1 << planes.length) - 1;
    return outside != 0 && outside & ~(sides >> planes.length) == 0;
  }

  /// The parts of the convex [polygon] outside the book: the polygon cut
  /// along each plane in turn ([PageTurnPolygon.cut]), every part along every
  /// plane that crosses it, with the parts within all the planes left out.
  /// Each part is convex.
  List<PageTurnPolygon> partsOutside(PageTurnPolygon polygon) {
    // Each part, and whether it is inside every plane it has been cut along.
    var parts = [(polygon, true)];
    for (final plane in planes) {
      final next = <(PageTurnPolygon, bool)>[];
      for (final (part, within) in parts) {
        final inside = PageTurnPolygon(), beyond = PageTurnPolygon();
        part.cut(plane, inside, beyond);
        if (inside.length > 0) next.add((inside, within));
        if (beyond.length > 0) next.add((beyond, false));
      }
      parts = next;
    }
    return [
      for (final (part, within) in parts)
        if (!within) part,
    ];
  }

  /// Adds to [into] the corners [partsOutside] puts on the edge from corner
  /// [from] to corner [to] of [polygon], in order from [from], leaving out
  /// the ends: the edge cut along each plane in turn, every piece of it along
  /// every plane that crosses it, at the corner [PageTurnPolygon.cut] puts
  /// there.
  void addPointsOn(
    PageTurnPolygon polygon,
    int from,
    int to,
    PageTurnPolygon into,
  ) {
    var points = _edge
      ..clear()
      ..addCorner(polygon, from)
      ..addCorner(polygon, to);
    var cut = _edgeCut;
    for (final plane in planes) {
      cut.clear();
      for (var k = 0; k < points.length; k++) {
        cut.addCorner(points, k);
        if (k + 1 == points.length) break;
        final overP = _over(plane, points.x(k), points.y(k), points.z(k));
        final overQ = _over(
          plane,
          points.x(k + 1),
          points.y(k + 1),
          points.z(k + 1),
        );
        if (_crosses(overP, overQ)) {
          cut.addCrossing(points, k, k + 1, overP, overQ);
        }
      }
      (points, cut) = (cut, points);
    }
    for (var k = 1; k + 1 < points.length; k++) {
      into.addCorner(points, k);
    }
  }
}

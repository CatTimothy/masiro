import 'dart:math' as math;
import 'dart:typed_data';

import 'page_turn_constants.dart';

/// A leaned page at one moment of the turn, cut into slices that fan out from
/// along the hinge to square to the pull, each turned by the side view's turn
/// at its place.
///
/// The flat page is described across it (along the hinge, from its start, 0
/// to [width]) and along it (from the hinge, 0 to 1), in page lengths. Where
/// it lies is in page lengths too: x across, y along the stack away from the
/// hinge, z up toward the viewer.
///
/// The slice lines, with the page held s along it: with an angle of 0 the lines
/// run along the hinge, p along the page. Leaned, the held spot's line runs
/// through the held spot square to the pull, and the lines up to it pass
/// through the fan point, where it meets the hinge's line before the hinge's
/// start (or the start itself, for a pull further round than the paper can
/// follow), so never inside the page. The line for the side view's place p
/// (0 at the hinge, s at the held spot) runs from the fan point through the
/// point p out from the hinge square to it, so along that line the slices lie
/// as the side view's strips do; past the held spot the lines run along the
/// held spot's line, p − s beyond it. Pulled at 90° and held at the hinge's
/// start, the slices up to the held spot's line have no width ([hasWidth]).
///
/// Each line is kept with a direction that has the paper of greater places
/// on its left.
///
/// Each slice is flat. The first turns about the hinge by the side view's first
/// strip's direction; each next one turns about the line it shares with the
/// slice before it by as much more as the side view's next strip turns
/// (`stripEnds`' directions). So the paper never stretches, the hinge stays
/// put, and with an angle of 0 the page is the side view along the whole hinge.
/// Slice i holds the places from i/n to (i + 1)/n, and the last slice every
/// place from (n − 1)/n on: the free edge's line, and on a leaned page the
/// paper further out than it.
///
/// Those turns can carry paper into the book: below the stack's top within
/// the original page. A slice that would ([turnsUp]) lays that paper on the
/// top instead ([turnedUp], [turnedUpOnLine]).
class LeanSlices {
  /// The page [width] page lengths across, pulled at the lean angle
  /// [leanAngle] in degrees and held at [fingerAcross] of the hinge's length
  /// from its start and [fingerStart] of the page's length in from its free
  /// edge, from the side view's strip [directions].
  ///
  /// The lean angle is from 0 to 90 inclusive, toward the hinge's far end (a
  /// pull toward its start is drawn as this one mirrored); its cosine is above
  /// 0 even at 90°, as π/2 rounds just short of a quarter turn.
  LeanSlices({
    required double leanAngle,
    required double fingerAcross,
    required double fingerStart,
    required Float64List directions,
    required this.width,
  }) : n = directions.length,
       _heldAcross = fingerAcross * width,
       _heldAlong = 1 - fingerStart,
       _parallel = leanAngle < PageTurnConstants.leastLeanAngle {
    if (!_parallel) {
      final angle = leanAngle * math.pi / 180;
      final cos = math.cos(angle), sin = math.sin(angle);
      final capped = _heldAcross * sin >= _heldAlong * cos;
      _alongSide = leanAngle == 90 && _heldAcross == 0;
      _heldFromFan = capped ? _heldAcross : _heldAlong * cos / sin;
      _fanA = _heldAcross - _heldFromFan;
      final (a, s) = _unit(_heldFromFan, _heldAlong);
      _spotA = a;
      _spotS = s;
    }
    _turns = Float64List(9 * n);
    _moves = Float64List(3 * n);
    _halfTurns = Float64List(n + 1);
    _faceUp = Float64List(n);
    _halfTurned = List.filled(n, false);
    _turnsUp = List.filled(n, null);
    // The turn and move so far, each fold, and the turn with the fold added.
    final r = Float64List(9)
      ..[0] = 1
      ..[4] = 1
      ..[8] = 1;
    final f = Float64List(9), turned = Float64List(9);
    var (m0, m1, m2) = (0.0, 0.0, 0.0);
    for (var i = 0; i < n; i++) {
      final (qa, qs, da, ds) = _line(i / n);
      final turn = i == 0 ? directions[0] : directions[i] - directions[i - 1];
      if (i > 0) _halfTurns[i] = turn / 2;
      _rotation(da, ds, turn, f);
      // The fold moves the point (qa, qs, 0) on its line nowhere.
      final g0 = qa - (f[0] * qa + f[1] * qs);
      final g1 = qs - (f[3] * qa + f[4] * qs);
      final g2 = -(f[6] * qa + f[7] * qs);
      m0 = r[0] * g0 + r[1] * g1 + r[2] * g2 + m0;
      m1 = r[3] * g0 + r[4] * g1 + r[5] * g2 + m1;
      m2 = r[6] * g0 + r[7] * g1 + r[8] * g2 + m2;
      _times(r, f, turned);
      r.setAll(0, turned);
      _turns.setRange(9 * i, 9 * i + 9, r);
      _moves
        ..[3 * i] = m0
        ..[3 * i + 1] = m1
        ..[3 * i + 2] = m2;
      _faceUp[i] = r[8] < 0 ? -1 : 1;
      _halfTurned[i] = directions[i] > math.pi;
    }
  }

  /// The page's width across, in page lengths.
  final double width;

  /// How many slices there are: the side view's strips.
  final int n;

  /// The held spot, across and along the page.
  final double _heldAcross, _heldAlong;

  /// Whether the page turns as at an angle of 0, the lines running along the
  /// hinge: at angles nearer 0 than [PageTurnConstants.leastLeanAngle].
  final bool _parallel;

  /// Whether the page is leaned: false at angles nearer 0 than
  /// [PageTurnConstants.leastLeanAngle], where it turns as at 0.
  bool get leans => !_parallel;

  /// What the slice lines on the flat page are made from, equal for slices
  /// whose lines are the same whatever their turns: the slice count, the
  /// page's width and, leaned, the held spot and the fan point.
  Object get lines => _parallel
      ? (n, width)
      : (
          n,
          width,
          _heldAcross,
          _heldAlong,
          _fanA,
          _heldFromFan,
          _spotA,
          _spotS,
          _alongSide,
        );

  /// Leaned: the fan point's place across the page, at or before the hinge's
  /// start, and how far the held spot is from it across the page, which is
  /// above 0.
  double _fanA = 0, _heldFromFan = 0;

  /// The held spot's line's direction across and along the page.
  double _spotA = 1, _spotS = 0;

  /// Whether the page is pulled at 90° and held at the hinge's start
  /// ([hasWidth]).
  bool _alongSide = false;

  /// Each slice's turn (a 3 × 3 matrix, row by row) and move, taking the flat
  /// page to where the slice lies.
  late final Float64List _turns, _moves;

  /// Half of the fold at each slice line, between the slices either side of
  /// it: 0 at the hinge's line and the free edge's, which bound one slice.
  late final Float64List _halfTurns;

  /// Which way each slice's paper turned up onto the stack's top would face
  /// ([turnedUp]): 1 up, where the slice's own normal points up or level, and
  /// −1 down.
  late final Float64List _faceUp;

  /// Whether each slice has turned more than half a turn.
  late final List<bool> _halfTurned;

  /// Whether each slice turns up ([turnsUp]), once asked.
  late final List<bool?> _turnsUp;

  /// Working space for the turn back about a slice's first line ([_normalIn]).
  final _back = Float64List(9);

  /// The line for place [p]: a point on it and its direction, across and
  /// along, with the paper of greater places on its left.
  (double, double, double, double) _line(double p) {
    if (_parallel) return (0, p, 1, 0);
    if (p <= _heldAlong) {
      final (a, s) = _unit(_heldFromFan, p);
      return (_fanA, 0, a, s);
    }
    final past = p - _heldAlong;
    return (
      _heldAcross - _spotS * past,
      _heldAlong + _spotA * past,
      _spotA,
      _spotS,
    );
  }

  /// The side view's place of the flat point ([a], [s]): the place of the
  /// line through it, 0 on the hinge's line.
  double placeOf(double a, double s) {
    if (_parallel) return s;
    final fromFan = _fromFan(a);
    final beyondHeld = _spotA * s - _spotS * fromFan;
    if (beyondHeld > 0) return _heldAlong + beyondHeld;
    if (s == 0) return 0;
    return _heldFromFan * s / fromFan;
  }

  /// How far across the page [a] is from the fan point.
  double _fromFan(double a) => a - _fanA;

  /// The slice that holds place [p], which is never negative.
  int _sliceOf(double p) => math.min(n - 1, (p * n).floor());

  /// Where the flat point ([across], [along]) lies as the side view's turns
  /// lay it. Paper a slice turns up onto the stack's top lies where
  /// [turnedUp] and, on a slice line, [turnedUpOnLine] lay it.
  (double, double, double) position(double across, double along) =>
      _placedIn(_sliceOf(placeOf(across, along)), across, along);

  /// Where slice [i]'s turn lays the flat point ([across], [along]).
  (double, double, double) _placedIn(int i, double across, double along) {
    final t = 9 * i, m = 3 * i;
    return (
      _turns[t] * across + _turns[t + 1] * along + _moves[m],
      _turns[t + 3] * across + _turns[t + 4] * along + _moves[m + 1],
      _turns[t + 6] * across + _turns[t + 7] * along + _moves[m + 2],
    );
  }

  /// The paper's normal at the flat point ([across], [along]), toward the
  /// viewer while the page lies flat: on a slice line halfway between the
  /// slices either side (the one slice's on the hinge's and free edge's
  /// lines), and between lines turning from one to the other with the place,
  /// so the shading runs smoothly over the fold.
  (double, double, double) normalAt(double across, double along) {
    final p = placeOf(across, along);
    final i = _sliceOf(p);
    return _normalIn(i, math.min(1.0, p * n - i));
  }

  /// The paper's normal on slice line [i], as [normalAt] gives it at a point
  /// on the line: the same all along it.
  (double, double, double) lineNormal(int i) => _normalIn(i, 0);

  /// The normal at the share [f] of the way from slice [i]'s first line to
  /// its next: the slice's own normal turned back about its first line by
  /// (1 − f) of the half fold there, and on about its next line by f of the
  /// half fold there.
  (double, double, double) _normalIn(int i, double f) {
    // About the next line: the flat normal (0, 0, 1) turned by f of its half
    // fold.
    final (_, _, nextA, nextS) = _line((i + 1) / n);
    final next = f * _halfTurns[i + 1];
    final sinNext = math.sin(next);
    final vx = sinNext * nextS, vy = -sinNext * nextA, vz = math.cos(next);
    // Then about the first line, back by (1 − f) of its half fold.
    final (_, _, firstA, firstS) = _line(i / n);
    final b = _back;
    _rotation(firstA, firstS, -(1 - f) * _halfTurns[i], b);
    final wx = b[0] * vx + b[1] * vy + b[2] * vz;
    final wy = b[3] * vx + b[4] * vy + b[5] * vz;
    final wz = b[6] * vx + b[7] * vy + b[8] * vz;
    // Then as the slice lies.
    final t = 9 * i;
    return (
      _turns[t] * wx + _turns[t + 1] * wy + _turns[t + 2] * wz,
      _turns[t + 3] * wx + _turns[t + 4] * wy + _turns[t + 5] * wz,
      _turns[t + 6] * wx + _turns[t + 7] * wy + _turns[t + 8] * wz,
    );
  }

  /// Whether slice [i] has any width on the page: every slice but, pulled at
  /// 90° and held at the hinge's start, those past the first, whose lines then
  /// run along the page's side or beyond it. Worked out, those slices come out
  /// a rounding's width wide, so they are told apart here.
  bool hasWidth(int i) => i == 0 || !_alongSide;

  /// Slice [i]'s own normal as it lies, toward the viewer while the page lies
  /// flat: across, along and up.
  (double, double, double) sliceNormal(int i) =>
      (_turns[9 * i + 2], _turns[9 * i + 5], _turns[9 * i + 8]);

  /// Whether slice [i] lays its paper below the stack's top in front of the
  /// hinge on the top ([turnedUp]): it holds paper ([hasWidth]), has not
  /// turned more than half a turn (past that the book hides it), and its turn
  /// carries some of its paper into the book ([_intoBook]).
  bool turnsUp(int i) =>
      _turnsUp[i] ??= hasWidth(i) && !_halfTurned[i] && _intoBook(i);

  /// Whether slice [i]'s turn carries some of its paper into the book: below
  /// the stack's top within the original page. The slice is flat, so that
  /// paper lies lowest at a corner of its part within the original page.
  bool _intoBook(int i) {
    (double, double, double) laid(double a, double s) => _placedIn(i, a, s);
    var part = [(0.0, 0.0), (width, 0.0), (width, 1.0), (0.0, 1.0)];
    for (final over in [
      if (i > 0) (double a, double s) => beyondPlace(i / n, a, s),
      if (i + 1 < n) (double a, double s) => -beyondPlace((i + 1) / n, a, s),
      (double a, double s) => laid(a, s).$1,
      (double a, double s) => width - laid(a, s).$1,
      (double a, double s) => laid(a, s).$2,
      (double a, double s) => 1 - laid(a, s).$2,
    ]) {
      part = _cutFlat(part, over);
    }
    return part.any((corner) => laid(corner.$1, corner.$2).$3 < 0);
  }

  /// The part of the flat convex [polygon] where [over] is at least 0, with a
  /// corner where an edge crosses it: [over] runs straight across the flat
  /// page.
  static List<(double, double)> _cutFlat(
    List<(double, double)> polygon,
    double Function(double a, double s) over,
  ) {
    final kept = <(double, double)>[];
    for (var k = 0; k < polygon.length; k++) {
      final (a0, s0) = polygon[k];
      final (a1, s1) = polygon[k + 1 < polygon.length ? k + 1 : 0];
      final o0 = over(a0, s0), o1 = over(a1, s1);
      if (o0 >= 0) kept.add((a0, s0));
      if (o0 < 0 && o1 > 0 || o0 > 0 && o1 < 0) {
        final f = o0 / (o0 - o1);
        kept.add((a0 + f * (a1 - a0), s0 + f * (s1 - s0)));
      }
    }
    return kept;
  }

  /// Whether the point [y] along the stack and [z] up from it lies below the
  /// stack's top in front of the hinge, where a slice that turns up
  /// ([turnsUp]) lays its paper on the top ([turnedUp]). Behind the hinge, the
  /// page turns onto the surface it lands on, and paper there lies as it is.
  static bool belowTop(double y, double z) => z < 0 && y > 0;

  /// Where slice [i], which turns up ([turnsUp]), lays its [point] that lies
  /// below the stack's top ([belowTop]): turned up about the line where the
  /// slice's plane meets the top, onto the top, continuing out from that line
  /// and flat past the book's edge, so the paper keeps its size and shape.
  /// With the slice's normal (nx, ny, nz) facing up, a point at height z
  /// moves by −(nx, ny)·z/(1 + nz).
  (double, double, double) turnedUp(int i, (double, double, double) point) {
    final (x, y, z) = point;
    final t = 9 * i;
    final rise = _faceUp[i] * z / (1 + _turns[t + 8].abs());
    return (x - _turns[t + 2] * rise, y - _turns[t + 5] * rise, 0);
  }

  /// The normal of slice [i]'s paper turned up onto the stack's top
  /// ([turnedUp]), toward the viewer while the page lies flat: straight up
  /// where that side of the slice faced up, or level, and straight down where
  /// it faced down.
  (double, double, double) turnedUpNormal(int i) => (0, 0, _faceUp[i]);

  /// Where the [point] of slice line [i] lies where it lies below the
  /// stack's top ([belowTop]) and a slice either side of the line turns up
  /// ([turnsUp]): halfway between where those slices lay it ([turnedUp]), so
  /// both share it. Null for any other point.
  (double, double, double)? turnedUpOnLine(
    int i,
    (double, double, double) point,
  ) {
    final (_, y, z) = point;
    if (!belowTop(y, z)) return null;
    final before = i > 0 && turnsUp(i - 1), after = i < n && turnsUp(i);
    if (!before && !after) return null;
    if (!before) return turnedUp(i, point);
    if (!after) return turnedUp(i - 1, point);
    final (x0, y0, _) = turnedUp(i - 1, point);
    final (x1, y1, _) = turnedUp(i, point);
    return ((x0 + x1) / 2, (y0 + y1) / 2, 0);
  }

  /// The normal of the paper turned up onto the stack's top on slice line
  /// [i] ([turnedUpOnLine]): as the slices either side that turn up face
  /// ([turnedUpNormal]), and straight up where they face opposite ways.
  (double, double, double) turnedUpLineNormal(int i) {
    final faces =
        (i > 0 && turnsUp(i - 1) ? _faceUp[i - 1] : 0) +
        (i < n && turnsUp(i) ? _faceUp[i] : 0);
    return (0, 0, faces < 0 ? -1 : 1);
  }

  /// Slice line [i]'s point and direction across and along the flat page:
  /// the line for place i/n, with the paper of greater places on its left.
  ({double pointA, double pointS, double dirA, double dirS}) line(int i) =>
      lineAt(i / n);

  /// The line for place [p] ([placeOf]): a point on it and its direction
  /// across and along the flat page, with the paper of greater places on its
  /// left.
  ({double pointA, double pointS, double dirA, double dirS}) lineAt(double p) {
    final (pointA, pointS, dirA, dirS) = _line(p);
    return (pointA: pointA, pointS: pointS, dirA: dirA, dirS: dirS);
  }

  /// How far the flat point ([across], [along]) is beyond the line for place
  /// [p], on the side away from the hinge: positive beyond it, negative
  /// before it.
  double beyondPlace(double p, double across, double along) {
    final (pa, ps, da, ds) = _line(p);
    final fromPoint = !_parallel && p <= _heldAlong
        ? _fromFan(across)
        : across - pa;
    return da * (along - ps) - ds * fromPoint;
  }

  /// The held spot's line on a leaned page as it lies: the fan point, which
  /// stays where it is, and the way from it toward the held spot, across,
  /// along and up. Every slice line up to it passes through the fan point and
  /// every one past it runs parallel to it.
  ({(double, double, double) point, (double, double, double) direction})
  get heldLine {
    final point = position(_fanA, 0);
    final (sx, sy, sz) = position(_heldAcross, _heldAlong);
    final dx = sx - point.$1, dy = sy - point.$2, dz = sz - point.$3;
    final length = math.sqrt(dx * dx + dy * dy + dz * dz);
    return (point: point, direction: (dx / length, dy / length, dz / length));
  }

  /// The unit vector along ([a], [s]), which is never (0, 0) here: from the
  /// fan point, a line's direction always has some of the way across, as the
  /// angle's cosine is above 0 and so the held spot is never level with the
  /// fan point across the page.
  static (double, double) _unit(double a, double s) {
    final l = math.sqrt(a * a + s * s);
    return (a / l, s / l);
  }

  /// The turn by [angle] about the direction ([da], [ds], 0), lifting the
  /// paper on its left toward the viewer: written into [into], row by row.
  static void _rotation(double da, double ds, double angle, Float64List into) {
    final c = math.cos(angle), s = math.sin(angle), k = 1 - c;
    into
      ..[0] = c + k * da * da
      ..[1] = k * da * ds
      ..[2] = s * ds
      ..[3] = k * ds * da
      ..[4] = c + k * ds * ds
      ..[5] = -s * da
      ..[6] = -s * ds
      ..[7] = s * da
      ..[8] = c;
  }

  /// The product of the turns [p] and [q], written into [into], which is
  /// neither of them.
  static void _times(Float64List p, Float64List q, Float64List into) {
    assert(!identical(into, p) && !identical(into, q));
    for (var r = 0; r < 3; r++) {
      for (var c = 0; c < 3; c++) {
        into[3 * r + c] =
            p[3 * r] * q[c] + p[3 * r + 1] * q[3 + c] + p[3 * r + 2] * q[6 + c];
      }
    }
  }
}

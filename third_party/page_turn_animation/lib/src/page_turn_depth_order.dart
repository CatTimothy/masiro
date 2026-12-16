import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'page_turn_constants.dart';

/// A cut through a piece on the canvas, (a, b, c): the part kept is where
/// a·x + b·y + c is at least 0.
typedef PageTurnCut = (double, double, double);

/// A piece in the painting order: the piece of the order's input, by its
/// place there, and the cuts that keep the part of it painted at this place
/// in the order; none where the piece is painted whole.
typedef PageTurnPaintedPiece = ({int piece, List<PageTurnCut> cuts});

/// The order to paint flat pieces of a page in, so that paper nearer the
/// camera covers paper behind it, as Newell, Newell and Sancha's depth sort
/// finds it.
///
/// Each piece is flat and convex, and given as the camera sees it:
/// - its corners on the canvas, each with its nearness to the camera, the
///   reciprocal of its depth, which on a flat piece runs straight across the
///   canvas, so that each piece lies in a plane of canvas x, canvas y and
///   nearness;
/// - the range of a measure of how far it is from the camera that only grows
///   along any line of sight, so that a piece wholly further than another by
///   the measure is behind it wherever they overlap;
/// - its flat group: the pieces of one group lie in one plane and never
///   overlap each other.
///
/// Pieces never pass through each other, as paper does not.
///
/// The pieces are taken from the furthest to the nearest by the furthest
/// each reaches, and each is painted once every piece behind it where they
/// overlap on the canvas (by more than [PageTurnConstants.overlapTolerance])
/// is: it is left waiting on those not yet painted. Of two pieces whose
/// measures overlap, the one nearer the camera at the middle of their overlap
/// is in front.
///
/// Pieces behind each other in a loop are taken apart by cutting one in two
/// along the plane of another it crosses, as some piece in a loop must, until
/// none wait; each piece is cut along each plane at most once, so this ends.
/// Should rounding leave a loop with no such crossing, its pieces are painted
/// furthest first.
final class PageTurnDepthOrder {
  PageTurnDepthOrder._();

  /// The order to paint the pieces in. Piece p's corners are [first][p] up to
  /// [first][p + 1] of [x], [y] (on the canvas) and [w] (nearness), in order
  /// round it; [near] and [far] are the ends of its measure's range, and
  /// [group] its flat group. The lists are only read.
  static List<PageTurnPaintedPiece> order({
    required Float64List x,
    required Float64List y,
    required Float64List w,
    required Int32List first,
    required Float64List near,
    required Float64List far,
    required Int32List group,
  }) {
    final depth = PageTurnDepthOrder._();
    var waiting = depth._walk([
      for (var p = 0; p + 1 < first.length; p++)
        _Piece(p, x, y, w, first[p], first[p + 1], near[p], far[p], group[p]),
    ]);
    while (waiting.isNotEmpty) {
      final cut = _cutIn(_loop(waiting.first));
      if (cut == null) {
        waiting.sort(_furthestFirst);
        depth._order.addAll([for (final p in waiting) p.painted]);
        break;
      }
      final (piece, nearer, further) = cut;
      waiting = depth._walk([
        for (final p in waiting)
          if (p != piece) p,
        nearer,
        further,
      ]);
    }
    return depth._order;
  }

  final _order = <PageTurnPaintedPiece>[];

  /// Working space for the overlap of two pieces' outlines ([_behind]): the
  /// corners kept so far and those kept from them, which grows as needed.
  Float64List _x = Float64List(16), _y = Float64List(16);
  Float64List _nextX = Float64List(16), _nextY = Float64List(16);

  static int _furthestFirst(_Piece p, _Piece q) => q.far.compareTo(p.far);

  /// Paints the [pieces] in order, leaving out those left waiting on each
  /// other in a loop, which it returns.
  List<_Piece> _walk(List<_Piece> pieces) {
    for (final p in pieces) {
      p.waitingOn = 0;
      p.waiters = p.waitsOn = null;
    }
    final byFar = [...pieces]..sort(_furthestFirst);
    final left = <_Piece>[];
    for (var k = 0; k < byFar.length; k++) {
      final d = byFar[k];
      for (var j = k + 1; j < byFar.length && byFar[j].far > d.near; j++) {
        if (_behind(byFar[j], d)) d.waitOn(byFar[j]);
      }
      left.removeWhere((e) => e.done);
      for (final e in left) {
        if (_behind(e, d)) d.waitOn(e);
      }
      if (d.waitingOn == 0) {
        _paint(d);
      } else {
        left.add(d);
      }
    }
    return [
      for (final d in left)
        if (!d.done) d,
    ];
  }

  /// Paints piece [d], then each piece left waiting whose last wait it was.
  void _paint(_Piece d) {
    final ready = [d];
    while (ready.isNotEmpty) {
      final p = ready.removeLast()..done = true;
      _order.add(p.painted);
      for (final waiter in p.waiters ?? const <_Piece>[]) {
        if (--waiter.waitingOn == 0) ready.add(waiter);
      }
    }
  }

  /// Whether piece [e] is behind piece [d] where they overlap on the canvas
  /// by more than [PageTurnConstants.overlapTolerance]: never where [e]'s
  /// measure reaches no further than [d]'s nearest or they are in one flat
  /// group; else, where they overlap, if [e] is wholly further by the
  /// measure, or further at the middle of their overlap, the average of its
  /// corners. Boxes round them that do not overlap rule it out at once; the
  /// overlap is [d]'s outline cut down to each edge of [e]'s, both convex.
  bool _behind(_Piece e, _Piece d) {
    if (!(e.far > d.near) ||
        e.group == d.group ||
        d.left >= e.right ||
        e.left >= d.right ||
        d.top >= e.bottom ||
        e.top >= d.bottom) {
      return false;
    }
    // Each cut along one of [e]'s edges adds at most one corner, so the
    // overlap has at most the corners of both pieces.
    final most = (d.to - d.from) + (e.to - e.from);
    if (most > _x.length) {
      _x = Float64List(most);
      _y = Float64List(most);
      _nextX = Float64List(most);
      _nextY = Float64List(most);
    }
    var keptX = _x, keptY = _y, nextX = _nextX, nextY = _nextY;
    var count = d.to - d.from;
    keptX.setRange(0, count, d.x, d.from);
    keptY.setRange(0, count, d.y, d.from);
    // Which way round [e]'s corners run, so that its inside is on the same
    // side of each of its edges.
    final ex = e.x, ey = e.y;
    final way = _turn(ex, ey, e.from, e.to) < 0 ? -1.0 : 1.0;
    for (var k = e.from; k < e.to && count > 0; k++) {
      final n = k + 1 < e.to ? k + 1 : e.from;
      // The cut along the edge from corner k to n that keeps [e]'s inside.
      final a = way * (ey[k] - ey[n]), b = way * (ex[n] - ex[k]);
      final cut = (a, b, -a * ex[k] - b * ey[k]);
      count = keptByCut(cut, keptX, keptY, null, 0, count, nextX, nextY, null);
      (keptX, nextX) = (nextX, keptX);
      (keptY, nextY) = (nextY, keptY);
    }
    if (count < 3) return false;
    final area = _turn(keptX, keptY, 0, count).abs() / 2;
    if (area <= PageTurnConstants.overlapTolerance) return false;
    if (e.near >= d.far) return true;
    var sumX = 0.0, sumY = 0.0;
    for (var j = 0; j < count; j++) {
      sumX += keptX[j];
      sumY += keptY[j];
    }
    final x = sumX / count, y = sumY / count;
    final (da, db, dc) = d.plane;
    final (ea, eb, ec) = e.plane;
    return da * x + db * y + dc > ea * x + eb * y + ec;
  }

  /// A loop of pieces left waiting, each waiting on the next and the last on
  /// the first, from the piece [start] waits on onward: each piece left
  /// waiting waits on one not yet painted.
  static List<_Piece> _loop(_Piece start) {
    final path = <_Piece>[];
    var p = start;
    while (!path.contains(p)) {
      path.add(p);
      p = p.waitsOn!.firstWhere((e) => !e.done);
    }
    return path.sublist(path.indexOf(p));
  }

  /// A piece of the [loop] and its two parts, cut along the plane of another
  /// piece of it that crosses it: the part nearer than that plane, then the
  /// part further; first of pieces next to each other in the loop, then of
  /// any two.
  static (_Piece, _Piece, _Piece)? _cutIn(List<_Piece> loop) {
    (_Piece, _Piece, _Piece)? along(_Piece p, _Piece q) {
      final (pa, pb, pc) = p.plane;
      final (qa, qb, qc) = q.plane;
      final (a, b, c) = (pa - qa, pb - qb, pc - qc);
      final nearer = p.part((a, b, c)), further = p.part((-a, -b, -c));
      return nearer.area > PageTurnConstants.overlapTolerance &&
              further.area > PageTurnConstants.overlapTolerance
          ? (p, nearer, further)
          : null;
    }

    final n = loop.length;
    for (final (p, q) in [
      for (var i = 0; i < n; i++) (i, (i + 1) % n),
      for (var i = 0; i < n; i++)
        for (var j = i + 2; j < n; j++) (i, j),
    ]) {
      final cut = along(loop[p], loop[q]) ?? along(loop[q], loop[p]);
      if (cut != null) return cut;
    }
    return null;
  }
}

/// A piece to paint, or a part of one cut along other pieces' planes.
final class _Piece {
  _Piece(
    this.source,
    this.x,
    this.y,
    this.w,
    this.from,
    this.to,
    this.near,
    this.far,
    this.group, [
    this.cuts = const [],
    this._plane,
  ]) {
    for (var k = from; k < to; k++) {
      if (x[k] < left) left = x[k];
      if (x[k] > right) right = x[k];
      if (y[k] < top) top = y[k];
      if (y[k] > bottom) bottom = y[k];
    }
  }

  /// The input piece it is, or is part of, by its place there; its corners,
  /// [from] up to [to] of [x], [y] (on the canvas) and [w] (nearness), in
  /// order round it; its measure's range; its flat group; the cuts that make
  /// it from its input piece; and the box round it on the canvas.
  final int source;
  final Float64List x, y, w;
  final int from, to;
  final double near, far;
  final int group;
  final List<PageTurnCut> cuts;
  double left = double.infinity, top = double.infinity;
  double right = double.negativeInfinity, bottom = double.negativeInfinity;

  /// Its place in the walk: whether it is painted, how many pieces not yet
  /// painted it waits on, the pieces waiting on it and the pieces it waits
  /// on.
  bool done = false;
  int waitingOn = 0;
  List<_Piece>? waiters, waitsOn;

  /// It as painted at its place in the order.
  PageTurnPaintedPiece get painted => (piece: source, cuts: cuts);

  /// Waits on piece [e], which is behind it and not yet painted.
  void waitOn(_Piece e) {
    waitingOn++;
    (e.waiters ??= []).add(this);
    (waitsOn ??= []).add(e);
  }

  /// Its plane, its nearness as a·x + b·y + c on the canvas, (a, b, c): from
  /// the normal to its corners (Newell's method); a part's is its input
  /// piece's.
  PageTurnCut get plane => _plane ??= _newell();
  PageTurnCut? _plane;

  PageTurnCut _newell() {
    var nx = 0.0, ny = 0.0, nw = 0.0;
    for (var k = from; k < to; k++) {
      final n = k + 1 < to ? k + 1 : from;
      nx += (y[k] - y[n]) * (w[k] + w[n]);
      ny += (w[k] - w[n]) * (x[k] + x[n]);
      nw += (x[k] - x[n]) * (y[k] + y[n]);
    }
    return (-nx / nw, -ny / nw, w[from] + (nx * x[from] + ny * y[from]) / nw);
  }

  /// The area on the canvas inside it.
  double get area => _turn(x, y, from, to).abs() / 2;

  /// The part of it the [cut] keeps ([keptByCut]).
  _Piece part(PageTurnCut cut) {
    final keptX = Float64List(2 * (to - from));
    final keptY = Float64List(keptX.length), keptW = Float64List(keptX.length);
    final count = keptByCut(cut, x, y, w, from, to, keptX, keptY, keptW);
    return _Piece(source, keptX, keptY, keptW, 0, count, near, far, group, [
      ...cuts,
      cut,
    ], plane);
  }
}

/// Twice the area inside the polygon of corners [from] up to [to] of [x] and
/// [y] (on the canvas), above 0 where its corners run one way round and below
/// 0 where they run the other.
double _turn(Float64List x, Float64List y, int from, int to) {
  var turn = 0.0;
  for (var k = from; k < to; k++) {
    final n = k + 1 < to ? k + 1 : from;
    turn += x[k] * y[n] - x[n] * y[k];
  }
  return turn;
}

/// The part the [cut] keeps of the convex polygon of corners [from] up to
/// [to] of [x] and [y] (on the canvas), and of [w] if given: its corners, in
/// order round it, with a corner where an edge crosses the cut, so at most
/// two from each edge, written into [keptX], [keptY] and [keptW] from the
/// first; it returns how many. A corner on the cut is kept once.
@visibleForTesting
int keptByCut(
  PageTurnCut cut,
  Float64List x,
  Float64List y,
  Float64List? w,
  int from,
  int to,
  Float64List keptX,
  Float64List keptY,
  Float64List? keptW,
) {
  final (a, b, c) = cut;
  var count = 0;
  var here = a * x[from] + b * y[from] + c;
  for (var k = from; k < to; k++) {
    final n = k + 1 < to ? k + 1 : from;
    final there = a * x[n] + b * y[n] + c;
    if (here >= 0) {
      keptX[count] = x[k];
      keptY[count] = y[k];
      keptW?[count] = w![k];
      count++;
    }
    if (here < 0 && there > 0 || here > 0 && there < 0) {
      final f = here / (here - there);
      keptX[count] = x[k] + f * (x[n] - x[k]);
      keptY[count] = y[k] + f * (y[n] - y[k]);
      keptW?[count] = w![k] + f * (w[n] - w[k]);
      count++;
    }
    here = there;
  }
  return count;
}

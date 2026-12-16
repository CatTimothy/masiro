part of '../page_turn_painter.dart';

/// The points [PageTurnPainter] draws a frame's slices through, on the flat
/// page ([a] across and [s] along, in page lengths) and where each lies and
/// is seen, each slice's corners and its triangles.
///
/// Each line that bounds a slice with width has points along it,
/// [_pointSpacing] apart, shared by the slices either side, so they meet
/// without gaps. A slice is laid in bands no wider than
/// [PageTurnConstants.slicePointSpacing], between lines of its own family
/// ([_halve]): a band's outline runs along its lines and round the page's
/// edge between them, and the last band takes all of the page past its first
/// line. Each outline is convex, and is laid in triangles across it one after
/// another along its length ([_across]), small enough for the image laid
/// evenly over each to follow the perspective.
class _SliceMesh {
  _SliceMesh(this.slices, _Camera camera)
    : _pointSpacing = _pointSpacingFor(slices, camera.pageLength) {
    var laidOut = false;
    final layout = _layouts.of((slices.lines, camera.pageLength), () {
      laidOut = true;
      _layOut();
      return _layout;
    });
    if (!laidOut) _adopt(layout);
    _placePoints(camera);
    _turnUp(camera);
  }

  /// The latest layouts of the points on the flat page, by what they depend
  /// on: the slice lines ([LeanSlices.lines]) and the page's length, which
  /// sets how far apart the points are ([_pointSpacingFor]). A straight
  /// page's lines are the same on every frame of its turn, so its layout is
  /// laid out once for the turn.
  static final _layouts = _Answers<(Object, double), _MeshLayout>(8);

  /// Lays the points out on the flat page, with each slice's corners and its
  /// triangles.
  void _layOut() {
    final n = slices.n;
    corners = _Ints();
    cornerFirst = Int32List(n + 1);
    triangles = _Ints();
    triangleFirst = Int32List(n + 1);
    // The lines bounding a slice with width, where they cross the page.
    final crossings = [
      for (var i = 0; i < n; i++)
        slices.hasWidth(i) || i > 0 && slices.hasWidth(i - 1)
            ? _crossings(slices.line(i))
            : null,
    ];
    lineFirst = Int32List(n + 1);
    for (var i = 0; i < n; i++) {
      lineFirst[i] = count;
      final crossing = crossings[i];
      _home = i;
      if (crossing != null) _addLine(crossing);
    }
    lineFirst[n] = count;
    edgeFirst = count;

    // While a slice is laid: its lines in order, each with its first and last
    // point, the page's corners on its outline and on its band's, and its
    // band's outline, as its points in order round it (the way the flat
    // page's corners run).
    final lines = <(_Crossing, int, int)>[];
    final beyond = <int>[], before = <int>[], band = <int>[];
    final outline = <int>[];
    final furthest = _pageCorners
        .map((corner) => corner.place)
        .reduce(math.max);
    for (var i = 0; i < n; i++) {
      cornerFirst[i] = corners.length;
      triangleFirst[i] = triangles.length;
      _home = -1 - i;
      final first = crossings[i];
      if (first == null || !slices.hasWidth(i)) continue;
      final next = i + 1 < n ? crossings[i + 1] : null;
      // The slice's lines in order: its own, its bands' ([_halve]; the last
      // slice's reaches as far as the furthest place on the page), and the
      // next slice's where it crosses the page.
      lines
        ..clear()
        ..add((first, lineFirst[i], lineFirst[i + 1] - 1));
      final q = next == null ? furthest : (i + 1) / n;
      for (final line in _halve(i / n, first, q, next)) {
        final start = count;
        _addLine(line);
        lines.add((line, start, count - 1));
      }
      if (next != null) {
        lines.add((next, lineFirst[i + 1], lineFirst[i + 2] - 1));
      }
      // A band's line meeting the page's edge at one of the page's corners
      // that is no end of the slice's own lines: the outlines either side
      // of it leave the corner out, as it is the line's own point.
      final ends = {
        first.round0 % 4,
        first.round1 % 4,
        if (next != null) ...[next.round0 % 4, next.round1 % 4],
      };
      bool atCorner(double round) =>
          round == round.floorToDouble() && !ends.contains(round % 4);
      beyond.clear();
      before.clear();
      final bandsLaid = next == null ? lines.length : lines.length - 1;
      for (var b = 0; b < bandsLaid; b++) {
        final (line, start, end) = lines[b];
        outline.clear();
        for (var k = start; k <= end; k++) {
          outline.add(k);
        }
        if (b + 1 == lines.length) {
          _round(line.round1, line.round0, outline, beyond);
        } else {
          final (nextLine, nextStart, nextEnd) = lines[b + 1];
          final bandLine = b + 1 < bandsLaid;
          _round(line.round1, nextLine.round1, outline, beyond);
          if (bandLine && atCorner(nextLine.round1)) beyond.add(nextEnd);
          for (var k = nextEnd; k >= nextStart; k--) {
            outline.add(k);
          }
          band.clear();
          if (bandLine && atCorner(nextLine.round0)) band.add(nextStart);
          _round(nextLine.round0, line.round0, outline, band);
          before.insertAll(0, band);
        }
        final along = b + 1 == lines.length ? line : lines[b + 1].$1;
        _across(outline, line.dirA + along.dirA, line.dirS + along.dirS);
      }
      final (_, start, end) = lines.first;
      corners.add(start);
      if (end != start) corners.add(end);
      beyond.forEach(corners.add);
      if (next != null) {
        final (_, nextStart, nextEnd) = lines.last;
        corners.add(nextEnd);
        if (nextStart != nextEnd) corners.add(nextStart);
      }
      before.forEach(corners.add);
    }
    cornerFirst[n] = corners.length;
    triangleFirst[n] = triangles.length;
  }

  /// The points laid out on the flat page ([_layOut]), each list holding only
  /// its points, for another mesh of the same layout to start from
  /// ([_adopt]).
  _MeshLayout get _layout => (
    a: Float64List.sublistView(a, 0, count).sublist(0),
    s: Float64List.sublistView(s, 0, count).sublist(0),
    homes: Int32List.sublistView(_homes, 0, count).sublist(0),
    count: count,
    lineFirst: lineFirst,
    edgeFirst: edgeFirst,
    corners: corners,
    cornerFirst: cornerFirst,
    triangles: triangles,
    triangleFirst: triangleFirst,
  );

  /// Starts from the points another mesh laid out ([_layout]). Its lists are
  /// only read: the points [_turnUp] adds go into lists of this mesh's own,
  /// as the point lists are full, and the triangles it cuts into new ones.
  void _adopt(_MeshLayout layout) {
    a = layout.a;
    s = layout.s;
    _homes = layout.homes;
    count = layout.count;
    lineFirst = layout.lineFirst;
    edgeFirst = layout.edgeFirst;
    corners = layout.corners;
    cornerFirst = layout.cornerFirst;
    triangles = layout.triangles;
    triangleFirst = layout.triangleFirst;
  }

  /// Places the points where they lie and where the camera sees them.
  void _placePoints(_Camera camera) {
    final n = slices.n;
    // Where each point lies and is seen, and the paper's normal there: a
    // line's points are found from its ends, its normal the same along it.
    x = Float64List(count);
    y = Float64List(count);
    z = Float64List(count);
    seenX = Float64List(count);
    seenY = Float64List(count);
    normalY = Float64List(count);
    normalZ = Float64List(count);
    void place(int k, (double, double, double) at, double ny, double nz) {
      final (px, py, pz) = at;
      final (canvasX, canvasY) = camera.seen(px, py, pz);
      x[k] = px;
      y[k] = py;
      z[k] = pz;
      seenX[k] = canvasX;
      seenY[k] = canvasY;
      normalY[k] = ny;
      normalZ[k] = nz;
    }

    for (var i = 0; i < n; i++) {
      final first = lineFirst[i], last = lineFirst[i + 1] - 1;
      if (last < first) continue;
      final (x0, y0, z0) = slices.position(a[first], s[first]);
      final (x1, y1, z1) = slices.position(a[last], s[last]);
      final (_, ny, nz) = slices.lineNormal(i);
      for (var k = first; k <= last; k++) {
        final f = last == first ? 0.0 : (k - first) / (last - first);
        place(
          k,
          ((1 - f) * x0 + f * x1, (1 - f) * y0 + f * y1, (1 - f) * z0 + f * z1),
          ny,
          nz,
        );
      }
    }
    for (var k = edgeFirst; k < count; k++) {
      final (_, ny, nz) = slices.normalAt(a[k], s[k]);
      place(k, slices.position(a[k], s[k]), ny, nz);
    }
  }

  /// Lays the paper that slices turning up ([LeanSlices.turnsUp]) carry below
  /// the stack's top on the top: the triangles are cut where they meet the top
  /// ([_cutAtTheTop]), so each point keeps one place shared by every triangle
  /// through it; the points are moved there ([_place]); and each such slice is
  /// outlined as its two flat pieces ([_outlinePieces]). The shadows are cast
  /// by the paper as the side view's turns lay it: paper on the top casts none.
  void _turnUp(_Camera camera) {
    final up = _pointsTurnedUp();
    if (up == null) return;
    final firstMeet = count;
    final onTopFirst = _cutAtTheTop(up.isUp);
    _place(camera, up, firstMeet);
    _outlinePieces(camera, up.isUp, onTopFirst);
  }

  /// Which points are turned up onto the stack's top (1 for those), and
  /// where each lies there, across and along: the points below the top in
  /// front of the hinge ([LeanSlices.belowTop]) of a slice that turns up
  /// ([LeanSlices.turnsUp]), or of a slice line beside one
  /// ([LeanSlices.turnedUpOnLine]). Null where there are none.
  _TurnedUp? _pointsTurnedUp() {
    _TurnedUp? up;
    for (var k = 0; k < count; k++) {
      if (!LeanSlices.belowTop(y[k], z[k])) continue;
      final home = _homes[k], point = (x[k], y[k], z[k]);
      final turned = home >= 0
          ? slices.turnedUpOnLine(home, point)
          : slices.turnsUp(-1 - home)
          ? slices.turnedUp(-1 - home, point)
          : null;
      if (turned == null) continue;
      up ??= (
        isUp: Uint8List(count),
        upX: Float64List(count),
        upY: Float64List(count),
      );
      up.isUp[k] = 1;
      up.upX[k] = turned.$1;
      up.upY[k] = turned.$2;
    }
    return up;
  }

  /// Cuts the triangles where they meet the stack's top as the side view's
  /// turns lay them, each slice's turned-up triangles after the rest, and
  /// gives where those start; the points the cut adds lie on the top at
  /// [_meetsAt]. Each edge from a point turned up to one above the top is cut
  /// once, at a point every triangle on the edge takes ([_cutAtTop]).
  Int32List _cutAtTheTop(Uint8List isUp) {
    final n = slices.n;
    final touched = Uint8List(n);
    for (var k = 0; k < isUp.length; k++) {
      if (isUp[k] == 0) continue;
      final home = _homes[k];
      if (home < 0) {
        touched[-1 - home] = 1;
      } else {
        if (home > 0) touched[home - 1] = 1;
        if (home < n) touched[home] = 1;
      }
    }
    final meets = <int, int>{};
    // The point where the edge from point p to point q of slice [slice]'s
    // triangles meets the top, or −1.
    int meetOn(int p, int q, int slice) {
      if (!(isUp[p] == 1 && z[q] > 0 || isUp[q] == 1 && z[p] > 0)) return -1;
      final (from, to) = p < q ? (p, q) : (q, p);
      return meets[from * isUp.length + to] ??= () {
        final f = z[from] / (z[from] - z[to]);
        final (fromHome, toHome) = (_homes[from], _homes[to]);
        _home = fromHome == toHome && fromHome >= 0 ? fromHome : -1 - slice;
        _meetsAt
          ..add(x[from] + f * (x[to] - x[from]))
          ..add(y[from] + f * (y[to] - y[from]));
        _add(a[from] + f * (a[to] - a[from]), s[from] + f * (s[to] - s[from]));
        return count - 1;
      }();
    }

    final cut = _Ints(), laid = _Ints();
    final firsts = Int32List(n + 1), onTopFirst = Int32List(n);
    for (var i = 0; i < n; i++) {
      firsts[i] = cut.length;
      final (from, to) = (triangleFirst[i], triangleFirst[i + 1]);
      if (touched[i] == 0) {
        for (var v = from; v < to; v++) {
          cut.add(triangles[v]);
        }
        onTopFirst[i] = cut.length;
        continue;
      }
      laid.length = 0;
      final turnsUp = slices.turnsUp(i);
      // Whether point k is turned up: the points the cut adds, after the
      // others, lie on the top.
      bool isTurnedUp(int k) => k < isUp.length && isUp[k] == 1;
      void add(int p, int q, int r) {
        final into =
            turnsUp && (isTurnedUp(p) || isTurnedUp(q) || isTurnedUp(r))
            ? laid
            : cut;
        into
          ..add(p)
          ..add(q)
          ..add(r);
      }

      for (var v = from; v < to; v += 3) {
        final (p, q, r) = (triangles[v], triangles[v + 1], triangles[v + 2]);
        _cutAtTop(
          p,
          q,
          r,
          meetOn(p, q, i),
          meetOn(q, r, i),
          meetOn(r, p, i),
          add,
        );
      }
      onTopFirst[i] = cut.length;
      for (var v = 0; v < laid.length; v++) {
        cut.add(laid[v]);
      }
    }
    firsts[n] = cut.length;
    _lyingTriangles = triangles;
    _lyingTriangleFirst = triangleFirst;
    triangles = cut;
    triangleFirst = firsts;
    return onTopFirst;
  }

  /// Moves the points turned [up] onto the stack's top, keeping where the side
  /// view's turns lay them for the shadows ([lyingX]), and places the
  /// points the cut added, from [firstMeet] on, where [_meetsAt] says. For its
  /// shading, a point faces as the paper it was turned up from, easing to face
  /// as paper lying on the top over [PageTurnConstants.foldSoftening] page
  /// lengths ([_easedTo]).
  void _place(_Camera camera, _TurnedUp up, int firstMeet) {
    // The lists in hand keep where the points lie now: the moves go into new
    // ones, grown to take the points the cut added.
    _lyingX = x;
    _lyingY = y;
    _lyingZ = z;
    Float64List grown(Float64List list) => Float64List(count)..setAll(0, list);
    x = grown(x);
    y = grown(y);
    z = grown(z);
    seenX = grown(seenX);
    seenY = grown(seenY);
    normalY = grown(normalY);
    normalZ = grown(normalZ);
    void place(int k, double px, double py, (double, double, double) n) {
      final (canvasX, canvasY) = camera.seen(px, py, 0);
      x[k] = px;
      y[k] = py;
      z[k] = 0;
      seenX[k] = canvasX;
      seenY[k] = canvasY;
      normalY[k] = n.$2;
      normalZ[k] = n.$3;
    }

    final (:isUp, :upX, :upY) = up;
    for (var k = 0; k < isUp.length; k++) {
      if (isUp[k] == 0) continue;
      final home = _homes[k];
      final (turnedFrom, lying) = home >= 0
          ? (slices.lineNormal(home), slices.turnedUpLineNormal(home))
          : (slices.normalAt(a[k], s[k]), slices.turnedUpNormal(-1 - home));
      // How far from where its paper meets the top the point lies, which
      // turning it up keeps: its depth below the top over the sine of the
      // angle its paper meets the top at.
      final fromTop = -z[k] / math.sqrt(1 - turnedFrom.$3 * turnedFrom.$3);
      place(
        k,
        upX[k],
        upY[k],
        _easedTo(turnedFrom, lying, fromTop / PageTurnConstants.foldSoftening),
      );
    }
    for (var k = firstMeet; k < count; k++) {
      final home = _homes[k];
      final m = 2 * (k - firstMeet);
      place(
        k,
        _meetsAt[m],
        _meetsAt[m + 1],
        home >= 0 ? slices.lineNormal(home) : slices.normalAt(a[k], s[k]),
      );
    }
  }

  /// Outlines the two flat pieces of each slice with triangles turned up
  /// ([pieces]), whose turned-up triangles start at [onTopFirst]: its outline
  /// as the side view's turns lay it ([lyingX]), cut where it meets the
  /// stack's top, each corner where it lies ([isUp] for those turned up).
  void _outlinePieces(_Camera camera, Uint8List isUp, Int32List onTopFirst) {
    for (var i = 0; i < slices.n; i++) {
      if (onTopFirst[i] == triangleFirst[i + 1]) continue;
      final above = <double>[], onTop = <double>[];
      void add(List<double> outline, double px, double py, double pz) {
        final (canvasX, canvasY) = camera.seen(px, py, pz);
        outline.addAll([px, py, pz, canvasX, canvasY]);
      }

      final from = cornerFirst[i], to = cornerFirst[i + 1];
      for (var c = from; c < to; c++) {
        final k = corners[c], next = corners[c + 1 < to ? c + 1 : from];
        final (kx, ky, kz) = (lyingX[k], lyingY[k], lyingZ[k]);
        final (nx, ny, nz) = (lyingX[next], lyingY[next], lyingZ[next]);
        final kUp = isUp[k] == 1, nextUp = isUp[next] == 1;
        if (!kUp) add(above, x[k], y[k], z[k]);
        if (kUp || kz == 0) add(onTop, x[k], y[k], z[k]);
        if (kUp && nz > 0 || nextUp && kz > 0) {
          final f = kz / (kz - nz);
          final (mx, my) = (kx + f * (nx - kx), ky + f * (ny - ky));
          add(above, mx, my, 0);
          add(onTop, mx, my, 0);
        }
      }
      pieces[i] = (
        above: Float64List.fromList(above),
        onTop: Float64List.fromList(onTop),
        onTopFirst: onTopFirst[i],
      );
    }
  }

  /// Adds ([add]) the triangle [p], [q], [r] as triangles that each lie on one
  /// side of the stack's top: itself where no edge meets the top ([onPq],
  /// [onQr] and [onRp], the points where the edges from p, q and r meet it, or
  /// −1), else its two sides, the side with three corners as two triangles.
  static void _cutAtTop(
    int p,
    int q,
    int r,
    int onPq,
    int onQr,
    int onRp,
    void Function(int, int, int) add,
  ) {
    final cuts =
        (onPq >= 0 ? 1 : 0) + (onQr >= 0 ? 1 : 0) + (onRp >= 0 ? 1 : 0);
    if (cuts == 0) {
      add(p, q, r);
    } else if (cuts == 1) {
      // The edge cut, its ends and the corner across from it, in turn.
      final (u, v, w, m) = onPq >= 0
          ? (p, q, r, onPq)
          : onQr >= 0
          ? (q, r, p, onQr)
          : (r, p, q, onRp);
      add(u, m, w);
      add(m, v, w);
    } else {
      // The corner alone on its side, w, between the two edges cut: from u
      // to v is the edge not cut.
      final (u, v, w, onVw, onWu) = onPq < 0
          ? (p, q, r, onQr, onRp)
          : onQr < 0
          ? (q, r, p, onRp, onPq)
          : (r, p, q, onPq, onQr);
      add(onVw, w, onWu);
      add(onWu, u, v);
      add(onWu, v, onVw);
    }
  }

  /// The unit vector the share [f] of the way from the unit vector [p] to
  /// the unit vector [q], eased in and out: [p] at 0, [q] at 1 and beyond,
  /// and where [f] is not a number (as rounding can make it for paper level
  /// with the top); [q] where they are opposite.
  static (double, double, double) _easedTo(
    (double, double, double) p,
    (double, double, double) q,
    double f,
  ) {
    final t = f >= 1 || f.isNaN ? 1.0 : math.max(f, 0.0);
    final e = t * t * (3 - 2 * t);
    final (x, y, z) = (
      p.$1 + (q.$1 - p.$1) * e,
      p.$2 + (q.$2 - p.$2) * e,
      p.$3 + (q.$3 - p.$3) * e,
    );
    final length = math.sqrt(x * x + y * y + z * z);
    return length == 0 ? q : (x / length, y / length, z / length);
  }

  /// The slices drawn through the points.
  final LeanSlices slices;

  /// How far apart the points along a line and along the page's edge are, in
  /// page lengths ([_pointSpacingFor]).
  final double _pointSpacing;

  /// How far apart the points along a line and along the page's edge are, in
  /// page lengths, for [slices] on a page [pageLength] logical pixels long:
  /// [PageTurnConstants.slicePointSpacing], or further where that moves the
  /// image no more than [PageTurnConstants.perspectiveTolerance] from where
  /// the camera sees it. Over a triangle whose corners lie a apart along a
  /// line and up to h apart in height, the image strays by at most
  /// L·D·h·(a + u·h / (D − 1)) / (4(D − 1)²) logical pixels: L the page's
  /// length, D the camera's height and u the corners' distance from the
  /// page's middle. The part that grows with a is held to the tolerance. h is
  /// at most a band's width b on a straight page, and a + b on a leaned one.
  static double _pointSpacingFor(LeanSlices slices, double pageLength) {
    const spacing = PageTurnConstants.slicePointSpacing;
    const d = PageTurnConstants.cameraDistance;
    // a·h at most k.
    const ofTolerance = 4 * (d - 1) * (d - 1) / d;
    final k = ofTolerance * PageTurnConstants.perspectiveTolerance / pageLength;
    final apart = slices.leans
        ? (math.sqrt(spacing * spacing + 4 * k) - spacing) / 2
        : k / math.min(1 / slices.n, spacing);
    return math.max(spacing, apart);
  }

  /// The page's corners, each with its place and how far round the page's
  /// edge it is.
  late final _pageCorners = [
    for (final (a, s) in [
      (0.0, 0.0),
      (slices.width, 0.0),
      (slices.width, 1.0),
      (0.0, 1.0),
    ])
      (a: a, s: s, place: slices.placeOf(a, s), round: _roundOf(a, s)),
  ];

  /// The points across and along the flat page, the first [count] of them.
  var a = Float64List(64), s = Float64List(64);

  /// What each point is of: the slice line it is on, from 0, or −1 − the
  /// slice it is in, off its lines; and that of the points being added.
  var _homes = Int32List(64);
  var _home = 0;

  /// How many points there are.
  int count = 0;

  /// Where each point lies, across, along and up; where the camera sees it
  /// on the canvas; and the paper's normal there, along and up.
  late Float64List x, y, z, seenX, seenY, normalY, normalZ;

  /// Where each point of the layout lies as the side view's turns lay it,
  /// across, along and up: where it lies ([x], [y] and [z]), but for the
  /// points turned up onto the stack's top ([_turnUp]), which lie where they
  /// were turned up from. The points the cut along the top adds are in none
  /// of the triangles the layout lays ([lyingTriangles]), so these do not
  /// hold them.
  Float64List get lyingX => _lyingX ?? x;
  Float64List get lyingY => _lyingY ?? y;
  Float64List get lyingZ => _lyingZ ?? z;
  Float64List? _lyingX, _lyingY, _lyingZ;

  /// Where the points the cut along the stack's top adds lie on the top
  /// ([_cutAtTheTop]), across and along, two numbers a point in the order
  /// they are added.
  final _meetsAt = <double>[];

  /// Where each slice line's points start: line i's are from lineFirst[i] up
  /// to lineFirst[i + 1], in order along the line, and none for a line that
  /// misses the page or bounds no slice with width.
  late final Int32List lineFirst;

  /// Where the points off the slice lines start, after every slice line's:
  /// along the page's edge and on the lines of the bands inside slices.
  late final int edgeFirst;

  /// Each slice's corners, as their points in order round it (the way the
  /// flat page's corners run): slice i's from cornerFirst[i] up to
  /// cornerFirst[i + 1], and none for a slice that holds no paper or has no
  /// width. They are the ends of its lines and the page's corners on its
  /// outline.
  late final _Ints corners;
  late final Int32List cornerFirst;

  /// Each slice's triangles, as their corners' points three at a time: slice
  /// i's from triangleFirst[i] up to triangleFirst[i + 1].
  late _Ints triangles;
  late Int32List triangleFirst;

  /// Each slice's triangles as the layout lays them ([triangles] and
  /// [triangleFirst] before [_turnUp] cuts them along the stack's top), for
  /// the shadows: their points are among those [lyingX] holds.
  _Ints get lyingTriangles => _lyingTriangles ?? triangles;
  Int32List get lyingTriangleFirst => _lyingTriangleFirst ?? triangleFirst;
  _Ints? _lyingTriangles;
  Int32List? _lyingTriangleFirst;

  /// The two flat pieces of each slice with paper turned up onto the stack's
  /// top ([_turnUp]): its paper at or above the top and its paper on the top,
  /// each its outline's corners in order, [_perCorner] numbers a corner, and
  /// where its triangles on the top start among the slice's.
  final pieces =
      <int, ({Float64List above, Float64List onTop, int onTopFirst})>{};

  /// The lines laid in the band from [line], for place [p], to [next], for
  /// place [q] (or the page's edge where that is null), so that each band
  /// between neighbouring lines reaches no further than
  /// [PageTurnConstants.slicePointSpacing] beyond its first; none for a band
  /// that already does. A wider band is halved by the line of its family
  /// through the middle of the longer stretch of the page's edge between its
  /// lines, which lies inside the band, so every halving shrinks the bands. A
  /// middle whose place rounds onto p or q would halve without end: a
  /// [StateError].
  List<_Crossing> _halve(double p, _Crossing line, double q, _Crossing? next) {
    if (_reach(p, q, next) <= PageTurnConstants.slicePointSpacing) {
      return const [];
    }
    final (from, to) = switch (next) {
      null => (line.round1, _furthestRound(line)),
      _
          when _length(line.round1, next.round1) >=
              _length(next.round0, line.round0) =>
        (line.round1, next.round1),
      _ => (next.round0, line.round0),
    };
    final (ma, ms) = _onEdge(from + _rounds(from, to) / 2);
    final mid = slices.placeOf(ma, ms);
    if (!(mid > p && mid < q)) {
      throw StateError('The line halving a band of the page lies outside it');
    }
    final midLine = _crossings(slices.lineAt(mid))!;
    return [
      ..._halve(p, line, mid, midLine),
      midLine,
      ..._halve(mid, midLine, q, next),
    ];
  }

  /// How far the paper of the band from the line for place [p] to [next],
  /// for place [q] (or to the page's edge where that is null), reaches beyond
  /// the line for p, or 0 where it reaches no further: at the next line's
  /// crossings or at the page's corners between.
  double _reach(double p, double q, _Crossing? next) => [
    if (next != null) ...[
      slices.beyondPlace(p, next.a0, next.s0),
      slices.beyondPlace(p, next.a1, next.s1),
    ],
    for (final corner in _pageCorners)
      if (corner.place > p && (next == null || corner.place < q))
        slices.beyondPlace(p, corner.a, corner.s),
  ].fold(0.0, math.max);

  /// How far round the page's edge the page's corner of the furthest place
  /// is, the first round the edge from [line]'s second crossing where two
  /// are as far.
  double _furthestRound(_Crossing line) {
    var furthest = _pageCorners.first;
    for (final corner in _pageCorners.skip(1)) {
      if (corner.place > furthest.place ||
          corner.place == furthest.place &&
              _length(line.round1, corner.round) <
                  _length(line.round1, furthest.round)) {
        furthest = corner;
      }
    }
    return furthest.round;
  }

  /// How far it is round the page's edge counterclockwise from [from] to [to]
  /// of the way round it ([_roundOf]), in shares of the way round.
  static double _rounds(double from, double to) =>
      to < from ? to + 4 - from : to - from;

  /// How long the page's edge is counterclockwise from [from] to [to] of the
  /// way round it ([_roundOf]), in page lengths.
  double _length(double from, double to) {
    final end = from + _rounds(from, to);
    var at = from, length = 0.0;
    while (at < end) {
      final next = math.min(end, at.floor() + 1.0);
      length += (next - at) * _sideLength(at);
      at = next;
    }
    return length;
  }

  /// How long the side of the page's edge [round] of the way round it
  /// ([_roundOf]) is on is, in page lengths: the page's width along the hinge
  /// and the free edge, 1 along the page's two sides.
  double _sideLength(double round) => round.floor().isEven ? slices.width : 1.0;

  /// The points' share of the page's edge: how far round it a point on it is,
  /// counterclockwise from the hinge's start: from 0 along the hinge (to 1 at
  /// its far end), up the far side, back along the free edge and down the
  /// near side to 4, back at the start.
  double _roundOf(double a, double s) {
    final width = slices.width;
    if (s == 0 && a < width) return a / width;
    if (a == width && s < 1) return 1 + s;
    if (s == 1 && a > 0) return 2 + (width - a) / width;
    return 3 + (1 - s);
  }

  /// The point [round] of the way round the page's edge ([_roundOf]).
  (double, double) _onEdge(double round) {
    final side = round.floor() % 4, f = round - round.floor();
    final width = slices.width;
    return switch (side) {
      0 => (f * width, 0.0),
      1 => (width, f),
      2 => (width - f * width, 1.0),
      _ => (0.0, 1 - f),
    };
  }

  /// How many pieces a stretch [length] page lengths long is drawn in, so
  /// that its points are no more than [_pointSpacing] apart.
  int _pieces(double length) => (length / _pointSpacing).ceil();

  /// Adds the point ([pointA], [pointS]), of [_home], with room for twice as
  /// many once there is none.
  void _add(double pointA, double pointS) {
    if (count == a.length) {
      final room = math.max(64, 2 * count);
      a = Float64List(room)..setAll(0, a);
      s = Float64List(room)..setAll(0, s);
      _homes = Int32List(room)..setAll(0, _homes);
    }
    a[count] = pointA;
    s[count] = pointS;
    _homes[count++] = _home;
  }

  /// Adds the points along [line], from its first crossing of the page's
  /// edge to its second, no more than [_pointSpacing] apart.
  void _addLine(_Crossing line) {
    final pieces = _pieces(line.length);
    for (var k = 0; k <= pieces; k++) {
      final f = pieces == 0 ? 0.0 : k / pieces;
      _add(
        line.a0 + f * (line.a1 - line.a0),
        line.s0 + f * (line.s1 - line.s0),
      );
    }
  }

  /// Where [line] crosses the page: its two crossings of the page's edge in
  /// order along its direction, each how far round the edge it is, how far
  /// apart they are, and its direction; null where it misses the page. Each
  /// crossing is set exactly on the side that bounds it, and held within the
  /// page against rounding.
  _Crossing? _crossings(
    ({double pointA, double pointS, double dirA, double dirS}) line,
  ) {
    final (pa, ps, da, ds) = (line.pointA, line.pointS, line.dirA, line.dirS);
    final width = slices.width;
    // How far along the line it is at each side, and which side bounds each
    // end: 0 along the hinge, 1 the far side, 2 the free edge, 3 the near
    // side.
    var from = (da > 0 ? -pa : width - pa) / da;
    var to = (da > 0 ? width - pa : -pa) / da;
    var fromSide = da > 0 ? 3 : 1, toSide = da > 0 ? 1 : 3;
    if (ds != 0) {
      final atStart = -ps / ds, atEnd = (1 - ps) / ds;
      final (enter, leave) = ds > 0 ? (atStart, atEnd) : (atEnd, atStart);
      if (enter > from) (from, fromSide) = (enter, ds > 0 ? 0 : 2);
      if (leave < to) (to, toSide) = (leave, ds > 0 ? 2 : 0);
    }
    if (from > to) return null;
    (double, double) onSide(double r, int side) {
      final pointA = (pa + r * da).clamp(0.0, width);
      final pointS = (ps + r * ds).clamp(0.0, 1.0);
      return switch (side) {
        0 => (pointA, 0.0),
        1 => (width, pointS),
        2 => (pointA, 1.0),
        _ => (0.0, pointS),
      };
    }

    final (a0, s0) = onSide(from, fromSide);
    final (a1, s1) = onSide(to, toSide);
    return (
      a0: a0,
      s0: s0,
      a1: a1,
      s1: s1,
      round0: _roundOf(a0, s0),
      round1: _roundOf(a1, s1),
      length: to - from,
      dirA: da,
      dirS: ds,
    );
  }

  /// Adds to the [outline] of the band being laid the page's edge
  /// counterclockwise from [from] to [to] of the way round it ([_roundOf]),
  /// not counting either end: the page's corners between, also added to
  /// [pageCorners], and points between them no more than [_pointSpacing] apart.
  void _round(
    double from,
    double to,
    List<int> outline,
    List<int> pageCorners,
  ) {
    final end = to < from ? to + 4 : to;
    var at = from;
    void through(double round, {required bool corner}) {
      final (pointA, pointS) = _onEdge(round);
      outline.add(count);
      if (corner) pageCorners.add(count);
      _add(pointA, pointS);
    }

    while (at < end) {
      final corner = at.floor() + 1.0;
      final next = math.min(end, corner);
      final length = (next - at) * _sideLength(at);
      final pieces = _pieces(length);
      for (var k = 1; k < pieces; k++) {
        through(at + (next - at) * k / pieces, corner: false);
      }
      if (next == corner && next < end) through(corner, corner: true);
      at = next;
    }
  }

  /// Lays the convex [outline] of the band being laid in triangles across it
  /// one after another along ([alongA], [alongS]): from its first point that
  /// way, each adds the next point along on one side or the other, whichever
  /// is nearer.
  void _across(List<int> outline, double alongA, double alongS) {
    final points = outline.length;
    if (points < 3) return;
    double along(int k) {
      final p = outline[k];
      return a[p] * alongA + s[p] * alongS;
    }

    var first = 0, last = 0;
    for (var k = 1; k < points; k++) {
      if (along(k) < along(first)) first = k;
      if (along(k) > along(last)) last = k;
    }
    var left = first, right = first;
    while (left != last || right != last) {
      final nextLeft = (left + 1) % points;
      final nextRight = (right - 1 + points) % points;
      final takeLeft =
          right == last ||
          (left != last && along(nextLeft) <= along(nextRight));
      final added = takeLeft ? nextLeft : nextRight;
      if (left != right) {
        triangles
          ..add(outline[left])
          ..add(outline[right])
          ..add(outline[added]);
      }
      if (takeLeft) {
        left = nextLeft;
      } else {
        right = nextRight;
      }
    }
  }
}

/// Ints added one after another: the first [length] of [list], which has
/// room for twice as many once it has none.
final class _Ints {
  var list = Int32List(64);
  var length = 0;

  int operator [](int k) => list[k];

  void add(int value) {
    if (length == list.length) list = Int32List(2 * length)..setAll(0, list);
    list[length++] = value;
  }
}

/// The points of a [_SliceMesh] laid out on the flat page
/// ([_SliceMesh._layOut]): where each is across ([a]) and along ([s]) and
/// what it is of ([homes]), the first [count] of them; where each slice
/// line's points start ([lineFirst]) and the points off the lines
/// ([edgeFirst]); and each slice's corners ([corners], [cornerFirst]) and
/// its triangles ([triangles], [triangleFirst]).
typedef _MeshLayout = ({
  Float64List a,
  Float64List s,
  Int32List homes,
  int count,
  Int32List lineFirst,
  int edgeFirst,
  _Ints corners,
  Int32List cornerFirst,
  _Ints triangles,
  Int32List triangleFirst,
});

/// The points of a [_SliceMesh] turned up onto the stack's top: which they are
/// ([isUp], 1 for those) and where each lies there, across ([upX]) and along
/// ([upY]).
typedef _TurnedUp = ({Uint8List isUp, Float64List upX, Float64List upY});

/// How many numbers each corner of a piece's outline takes
/// ([_SliceMesh.pieces]): where it lies, across, along and up, then where the
/// camera sees it on the canvas.
const _perCorner = 5;

/// Where a line crosses the page ([_SliceMesh._crossings]): its two crossings
/// of the page's edge in order along its direction, across ([a0], [a1]) and
/// along ([s0], [s1]), each how far round the edge it is ([round0],
/// [round1]), how far apart they are ([length]), and its direction across
/// and along ([dirA], [dirS]).
typedef _Crossing = ({
  double a0,
  double s0,
  double a1,
  double s1,
  double round0,
  double round1,
  double length,
  double dirA,
  double dirS,
});

part of '../page_turn_painter.dart';

/// Triangles to draw on the canvas with one call, each with its corners'
/// colours and spots in an image. A triangle through the frame's points
/// ([addPoints]) shares each point's vertex with the other triangles through
/// it; the corners of a polygon's triangles ([add]) are vertices of their own.
/// A triangle thinner on the canvas than
/// [PageTurnConstants.leastBlendedThickness] is drawn all in the mean of its
/// corners' colours ([_meanIfThin]), so its corners are vertices of its own
/// too.
class PageTurnTriangles {
  /// The triangles through the frame's [points], seen on the canvas at
  /// [seenX] and [seenY], with room for a vertex a point and for [corners]
  /// corners before the room grows.
  PageTurnTriangles(
    Float64List seenX,
    Float64List seenY,
    int points, {
    int corners = 0,
  }) : _pointPositions = Float32List(2 * points),
       _vertexOf = Int32List(points),
       _batchOf = Int32List(points),
       _indices = Uint16List(corners) {
    for (var k = 0; k < points; k++) {
      _pointPositions
        ..[2 * k] = seenX[k]
        ..[2 * k + 1] = seenY[k];
    }
    _growVertices(math.min(points, maxVertices));
  }

  /// The most vertices one draw takes: its indices are 16 bits.
  static const maxVertices = 1 << 16;

  /// Each point's place on the canvas as drawn, two numbers a point.
  final Float32List _pointPositions;

  /// Each point's vertex, where it has one in the triangles to draw now: in
  /// the batch [_batchOf] gives, which is [_batch].
  final Int32List _vertexOf, _batchOf;
  var _batch = 1;

  var _positions = Float32List(0), _spots = Float32List(0);
  var _colours = Int32List(0);
  Uint16List _indices;

  /// How many vertices there are, and how many corners: three a triangle.
  int _vertexCount = 0, _cornerCount = 0;

  /// Whether there are no triangles to draw.
  bool get isEmpty => _cornerCount == 0;

  /// Whether [vertices] more vertices fit in one draw.
  bool hasRoom(int vertices) => _vertexCount + vertices <= maxVertices;

  /// How many vertices the triangles to draw have.
  @visibleForTesting
  int get vertexCount => _vertexCount;

  /// The triangles' corners as they are drawn, three a triangle: each where
  /// it is on the canvas, in its colour, at its spot in an image.
  @visibleForTesting
  List<(double, double, int, double, double)> get cornersDrawn => [
    for (final vertex in Uint16List.sublistView(_indices, 0, _cornerCount))
      (
        _positions[2 * vertex],
        _positions[2 * vertex + 1],
        _colours[vertex],
        _spots[2 * vertex],
        _spots[2 * vertex + 1],
      ),
  ];

  /// Adds the triangle through points [p], [q] and [r], each in its colour in
  /// [pointColours] (or 0 without them) and at its spot in [pointSpots] (two
  /// numbers a point). The colours and spots are the same for every triangle
  /// until the triangles are drawn ([clear]).
  void addPoints(
    int p,
    int q,
    int r,
    Int32List? pointColours,
    Float32List pointSpots,
  ) {
    final positions = _pointPositions;
    final mean = _meanIfThin(
      positions,
      p,
      q,
      r,
      pointColours?[p] ?? 0,
      pointColours?[q] ?? 0,
      pointColours?[r] ?? 0,
    );
    _roomFor(3, 3);
    for (var corner = 0; corner < 3; corner++) {
      final k = corner == 0 ? p : (corner == 1 ? q : r);
      if (mean == null && _batchOf[k] == _batch) {
        _indices[_cornerCount++] = _vertexOf[k];
        continue;
      }
      final vertex = _put(
        positions[2 * k],
        positions[2 * k + 1],
        mean ?? pointColours?[k] ?? 0,
        pointSpots[2 * k],
        pointSpots[2 * k + 1],
      );
      _indices[_cornerCount++] = vertex;
      if (mean == null) {
        _batchOf[k] = _batch;
        _vertexOf[k] = vertex;
      }
    }
  }

  /// Adds the corner at ([x], [y]) on the canvas, in [colour], at the spot
  /// ([u], [v]) of an image, as a vertex of its own; every third corner ends
  /// a triangle.
  void add(double x, double y, int colour, double u, double v) {
    _roomFor(1, 1);
    _indices[_cornerCount++] = _put(x, y, colour, u, v);
    if (_cornerCount % 3 != 0) return;
    final first = _vertexCount - 3;
    final mean = _meanIfThin(
      _positions,
      first,
      first + 1,
      first + 2,
      _colours[first],
      _colours[first + 1],
      _colours[first + 2],
    );
    if (mean != null) {
      _colours[first] = _colours[first + 1] = _colours[first + 2] = mean;
    }
  }

  /// The triangles to draw, with their spots in an image and, if [coloured],
  /// their colours.
  ui.Vertices vertices({required bool coloured}) => ui.Vertices.raw(
    ui.VertexMode.triangles,
    Float32List.sublistView(_positions, 0, 2 * _vertexCount),
    textureCoordinates: Float32List.sublistView(_spots, 0, 2 * _vertexCount),
    colors: coloured ? Int32List.sublistView(_colours, 0, _vertexCount) : null,
    indices: Uint16List.sublistView(_indices, 0, _cornerCount),
  );

  /// Starts the next triangles to draw, with none.
  void clear() {
    _vertexCount = _cornerCount = 0;
    _batch++;
  }

  /// Room for [vertices] more vertices and [corners] more corners.
  void _roomFor(int vertices, int corners) {
    if (_vertexCount + vertices > _colours.length) {
      _growVertices(2 * (_vertexCount + vertices));
    }
    if (_cornerCount + corners > _indices.length) {
      _indices = Uint16List(2 * (_cornerCount + corners))
        ..setRange(0, _cornerCount, _indices);
    }
  }

  /// Room for [room] vertices, keeping those there are.
  void _growVertices(int room) {
    _positions = Float32List(2 * room)
      ..setRange(0, 2 * _vertexCount, _positions);
    _spots = Float32List(2 * room)..setRange(0, 2 * _vertexCount, _spots);
    _colours = Int32List(room)..setRange(0, _vertexCount, _colours);
  }

  /// Puts the next vertex, as [add] takes it, and gives its index: one a
  /// draw's 16 bits hold, as [hasRoom] is asked first.
  int _put(double x, double y, int colour, double u, double v) {
    assert(_vertexCount < maxVertices);
    final vertex = _vertexCount++;
    _positions
      ..[2 * vertex] = x
      ..[2 * vertex + 1] = y;
    _spots
      ..[2 * vertex] = u
      ..[2 * vertex + 1] = v;
    _colours[vertex] = colour;
    return vertex;
  }

  /// The mean of the colours [c0], [c1] and [c2] of the triangle through
  /// vertices [p], [q] and [r] of [positions] (two numbers a vertex, on the
  /// canvas), channel by channel, where they differ and it is thinner across
  /// its longest side than the least thickness: twice its area over that
  /// side's length. Null otherwise.
  static int? _meanIfThin(
    Float32List positions,
    int p,
    int q,
    int r,
    int c0,
    int c1,
    int c2,
  ) {
    if (c0 == c1 && c1 == c2) return null;
    final x0 = positions[2 * p], y0 = positions[2 * p + 1];
    final x1 = positions[2 * q], y1 = positions[2 * q + 1];
    final x2 = positions[2 * r], y2 = positions[2 * r + 1];
    final twiceArea = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0);
    final longest = math.max(
      (x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0),
      math.max(
        (x2 - x1) * (x2 - x1) + (y2 - y1) * (y2 - y1),
        (x0 - x2) * (x0 - x2) + (y0 - y2) * (y0 - y2),
      ),
    );
    const least = PageTurnConstants.leastBlendedThickness;
    if (twiceArea * twiceArea >= least * least * longest) return null;
    var mean = 0;
    for (var shift = 0; shift < 32; shift += 8) {
      final sum =
          (c0 >> shift & 0xFF) + (c1 >> shift & 0xFF) + (c2 >> shift & 0xFF);
      mean |= (sum / 3).round() << shift;
    }
    return mean;
  }
}

/// How far the point ([x], [y], [z]) is inside the [plane] (cx, cy, cz, c):
/// cx·x + cy·y + cz·z + c.
double _over(
  (double, double, double, double) plane,
  double x,
  double y,
  double z,
) {
  final (cx, cy, cz, c) = plane;
  return cx * x + cy * y + cz * z + c;
}

/// Whether an edge whose ends are [over] and [overNext] inside a plane
/// ([_over]) crosses it: one end above 0 and the other below.
bool _crosses(double over, double overNext) =>
    over < 0 ? overNext > 0 : over > 0 && overNext < 0;

/// A convex polygon of the page, cut by planes ([cut]): its corners in order
/// round it, each where it lies, across, along and up (x, y, z), its flat
/// point (a, s) and how dark it is (d).
final class PageTurnPolygon {
  /// The numbers a corner takes.
  static const _stride = 6;

  /// How far each corner of the polygon being cut ([cut]) is inside the
  /// plane: one list for every cut, as no cut runs inside another.
  static var _overs = Float64List(64);

  /// The corners, [_stride] numbers each: the first [length] of them.
  var _corners = Float64List(0);
  var _length = 0;

  /// How many corners there are.
  int get length => _length;

  /// Takes out every corner.
  void clear() => _length = 0;

  /// Corner [k]'s place, flat point and darkness.
  double x(int k) => _corners[_stride * k];
  double y(int k) => _corners[_stride * k + 1];
  double z(int k) => _corners[_stride * k + 2];
  double a(int k) => _corners[_stride * k + 3];
  double s(int k) => _corners[_stride * k + 4];
  double d(int k) => _corners[_stride * k + 5];

  /// Adds the corner at ([x], [y], [z]), its flat point ([a], [s]), as dark
  /// as [d].
  void add(double x, double y, double z, double a, double s, double d) {
    final at = _next();
    _corners
      ..[at] = x
      ..[at + 1] = y
      ..[at + 2] = z
      ..[at + 3] = a
      ..[at + 4] = s
      ..[at + 5] = d;
  }

  /// Adds [polygon]'s corner [k].
  void addCorner(PageTurnPolygon polygon, int k) {
    final at = _next(), from = _stride * k;
    for (var j = 0; j < _stride; j++) {
      _corners[at + j] = polygon._corners[from + j];
    }
  }

  /// Adds the corner where the edge from [polygon]'s corner [p] to its corner
  /// [q], [overP] and [overQ] inside a plane ([_over]), crosses it: worked out
  /// from the edge's end first in x, then y, then z, so polygons sharing the
  /// edge put the same corner on it.
  void addCrossing(
    PageTurnPolygon polygon,
    int p,
    int q,
    double overP,
    double overQ,
  ) {
    if (!polygon._comesFirst(p, q)) {
      addCrossing(polygon, q, p, overQ, overP);
      return;
    }
    final f = overP / (overP - overQ);
    final at = _next(), from = polygon._corners;
    final (atP, atQ) = (_stride * p, _stride * q);
    for (var j = 0; j < _stride; j++) {
      _corners[at + j] = from[atP + j] + f * (from[atQ + j] - from[atP + j]);
    }
  }

  /// Adds the middle of [polygon]: the mean of its corners.
  void addMiddle(PageTurnPolygon polygon) {
    final at = _next(), from = polygon._corners;
    for (var j = 0; j < _stride; j++) {
      var sum = 0.0;
      for (var k = 0; k < polygon.length; k++) {
        sum += from[_stride * k + j];
      }
      _corners[at + j] = sum / polygon.length;
    }
  }

  /// Cuts this polygon along the [plane]: its part inside it ([_over] at
  /// least 0) goes into [inside], with a corner where each edge crosses the
  /// plane ([_crosses]), and its part where it is at most 0 into [outside], if
  /// given, the two meeting along the plane. A corner on the plane is in both,
  /// and a polygon on one side of it, other than corners on it, is wholly in
  /// that side's part. [inside] and [outside] are other polygons, and lose
  /// the corners they had.
  void cut(
    (double, double, double, double) plane,
    PageTurnPolygon inside, [
    PageTurnPolygon? outside,
  ]) {
    assert(
      !identical(inside, this) &&
          !identical(outside, this) &&
          !identical(inside, outside),
    );
    inside.clear();
    outside?.clear();
    final count = _length;
    if (_overs.length < count) _overs = Float64List(2 * count);
    final over = _overs;
    var below = false, above = false;
    for (var k = 0; k < count; k++) {
      final o = over[k] = _over(plane, x(k), y(k), z(k));
      below = below || o < 0;
      above = above || o > 0;
    }
    if (!below || !above) {
      final into = below ? outside : inside;
      for (var k = 0; k < count && into != null; k++) {
        into.addCorner(this, k);
      }
      return;
    }
    for (var k = 0; k < count; k++) {
      final next = k + 1 < count ? k + 1 : 0;
      if (over[k] >= 0) inside.addCorner(this, k);
      if (over[k] <= 0) outside?.addCorner(this, k);
      if (!_crosses(over[k], over[next])) continue;
      inside.addCrossing(this, k, next, over[k], over[next]);
      outside?.addCorner(inside, inside.length - 1);
    }
  }

  /// Whether corner [p] comes before corner [q] by x, then y, then z.
  bool _comesFirst(int p, int q) {
    if (x(p) != x(q)) return x(p) < x(q);
    if (y(p) != y(q)) return y(p) < y(q);
    return z(p) <= z(q);
  }

  /// Makes room for one more corner and gives where it starts.
  int _next() {
    final at = _stride * _length++;
    if (at + _stride > _corners.length) {
      _corners = Float64List(math.max(16 * _stride, 2 * (at + _stride)))
        ..setRange(0, at, _corners);
    }
    return at;
  }
}

/// The page turn's painter ([PageTurnPainter]) and what it draws with: the
/// mesh of a frame's slices, the triangles and polygons it draws and cuts,
/// the book under the page, and the camera and the lamp.
///
/// The engine names its numbers with letters, as its maths does:
/// - a, s: a point of the flat page, across it and along it from the hinge,
///   in page lengths;
/// - x, y, z: where a point lies, across the page, along the stack from the
///   hinge and up, in page lengths;
/// - p, q, r: the points of a triangle or of an edge;
/// - t: the turn's progress through the side view;
/// - d: how dark a point is shaded;
/// - k, n: an index and a count.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'finger_modifier.dart';
import 'page_turn_constants.dart';
import 'page_turn_depth_order.dart';
import 'page_turn_direction.dart';
import 'page_turn_edge.dart';
import 'page_turn_hinge.dart';
import 'page_turn_inputs.dart';
import 'page_turn_lean.dart';
import 'page_turn_style.dart';

part 'painter/book.dart';
part 'painter/camera.dart';
part 'painter/shadow_blurs.dart';
part 'painter/slice_mesh.dart';
part 'painter/triangles.dart';

/// Custom painter that renders the page turn animation.
///
/// The page is drawn as slices across it, folded by the side view's strips
/// ([stripEnds]) and leaned toward the pull ([LeanSlices]); at a lean angle
/// of 0 the slices are the strips, along the hinge. Each frame:
/// 1. The page is placed ([_Camera]): the hinge edge sets which way its
///    length runs on screen, a backward turn is the forward turn run from its
///    end back to its start, and a page leaned toward the hinge's start is
///    the page leaned as far toward its far end, seen mirrored. Where the
///    straight page goes out of sight before the end of the turn, the
///    progress runs only up to there ([_outOfSight]) and a leaned page's
///    lean eases out on the way ([_drawnLean]).
/// 2. Each slice is laid in triangles through points on its outline, seen in
///    perspective from a camera over the page's centre ([_SliceMesh]). Paper
///    a turn would carry into the book is laid on the stack's top instead
///    ([_SliceMesh._turnUp]).
/// 3. The pieces are painted so that paper nearer the camera covers paper
///    behind it ([_paintingOrder]), the paper the book hides left out
///    ([_Book]), each triangle with its side's image ([backImage] on the
///    back, or the plain [PageTurnStyle.backgroundColor]) and its shading
///    over it together, so paper in front is never darkened by the shading
///    of paper behind it. Where an image is see-through the page has no paper
///    and nothing is drawn: not the shading and not, on a back without an
///    image, the plain colour, which takes the front image's outline. No paper
///    is clipped on the canvas: triangles are cut along the cuts and the book's
///    edges, still meeting their neighbours at shared corners.
/// 4. The shadow and shading come from a lamp along the hinge
///    ([PageTurnLamp]): the page's shadow on the surfaces under it
///    ([_paintSurfaceShadow]), cast by the coverage of the side of the
///    paper facing the lamp, and its shading by how much less each point
///    faces the lamp than flat paper ([LeanSlices.normalAt]), both in
///    [PageTurnStyle.shadowColor] at a share of [PageTurnStyle.shadowOpacity].
///    At an opacity of 0 neither is worked out.
///
/// [PageTurnAnimation] paints with it and [PageTurnDragProgress] reads where
/// it draws the paper; it is not exported from the package's library.
class PageTurnPainter extends CustomPainter {
  /// Creates a page turn painter.
  ///
  /// Throws an [ArgumentError] if [completionAngle], [fingerStart],
  /// [fingerAcross] or [leanAngle] is outside the range [PageTurnInputs]
  /// gives, or [style] breaks its rules ([PageTurnStyleRules.validate]).
  PageTurnPainter({
    required this.image,
    required this.progress,
    required this.direction,
    required this.edge,
    required this.style,
    required this.shadowBlurs,
    this.backImage,
    this.completionAngle = PageTurnInputs.standardCompletionAngle,
    this.fingerStart = PageTurnInputs.standardFingerStart,
    this.fingerAcross = PageTurnInputs.standardFingerAcross,
    this.leanAngle = PageTurnInputs.standardLeanAngle,
  }) {
    PageTurnInputs.validate(
      completionAngle: completionAngle,
      fingerStart: fingerStart,
      fingerAcross: fingerAcross,
      leanAngle: leanAngle,
    );
    style.validate();
    assert(shadowBlurs.isFor(style));
  }

  /// The image to render with the page turn effect.
  final ui.Image image;

  /// {@macro page_turn_animation.backImage}
  final ui.Image? backImage;

  /// The current animation progress from 0.0 (start) to 1.0 (complete).
  final double progress;

  /// The direction of the page turn animation.
  final PageTurnDirection direction;

  /// The edge where the page turn hinge is located.
  final PageTurnEdge edge;

  /// {@macro page_turn_animation.completionAngle}
  final double completionAngle;

  /// {@macro page_turn_animation.fingerStart}
  final double fingerStart;

  /// {@macro page_turn_animation.fingerAcross}
  final double fingerAcross;

  /// {@macro page_turn_animation.leanAngle}
  final double leanAngle;

  /// Visual styling configuration for the animation.
  final PageTurnStyle style;

  /// The heights the page's shadow is blurred at in [style] and the paints
  /// it is drawn with, made for the style's blur radius and shadow colour
  /// by whatever paints its frames ([PageTurnShadowBlurs.of]).
  final PageTurnShadowBlurs shadowBlurs;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final frame = _frameOf(size);
    final shown = _piecesShown(frame);
    final drawn = _paintingOrder(shown, frame.mesh, frame.directions);
    final cutCorners = _cornersCutByBook(frame, shown);

    // The shadow and shading, from the lamp over the hinge. With the shadows
    // off, none of it is worked out.
    final shading = style.shadowOpacity > 0;
    final lamp = PageTurnLamp(height: style.lampDistanceFromPage);
    final laid = _laidImages(frame.camera);
    if (shading) {
      _paintSurfaceShadow(canvas, frame.mesh, frame.camera, lamp);
    }
    final shades = _shades(frame.mesh, lamp, shading: shading);

    _drawPieces(canvas, frame, shown, drawn, cutCorners, shades, laid);
    for (final (:shader, length: _, breadth: _, fromHinge: _) in laid) {
      shader.dispose();
    }
  }

  /// The frame on a canvas of [size]: the page as the camera sees it
  /// ([_Camera]), mirrored for a lean toward the hinge's start, and its
  /// slices; a backward turn is the forward turn run from its end back to
  /// its start.
  _Frame _frameOf(Size size) {
    final camera = _Camera(size, edge, leanAngle);
    final clampedProgress = progress.clamp(0.0, 1.0);
    final strips = _stripCount(style, camera.pageLength);
    final turned = direction == PageTurnDirection.forward
        ? clampedProgress
        : 1 - clampedProgress;
    final t = turned * _outOfSight(style, completionAngle, fingerStart, strips);
    final (y: _, z: _, :directions) = stripEnds(
      t: t,
      curlIntensity: style.curlIntensity,
      completionAngle: completionAngle,
      fingerStart: fingerStart,
      strips: strips,
    );
    final slices = LeanSlices(
      leanAngle: _drawnLean(turned, strips).abs(),
      fingerAcross: camera.mirrored ? 1 - fingerAcross : fingerAcross,
      fingerStart: fingerStart,
      directions: directions,
      width: camera.width,
    );
    return _Frame(camera, slices, directions, _SliceMesh(slices, camera));
  }

  /// The pieces drawn: each slice, or a turned-up slice's two flat pieces
  /// ([_SliceMesh.pieces]), and whether the camera sees its back, its corners
  /// running the other way round from the flat page's. A slice the book
  /// hides wholly is left out.
  static List<_Shown> _piecesShown(_Frame frame) {
    final _Frame(:camera, :slices, :directions, :mesh, :book) = frame;
    final (seenX, seenY) = (mesh.seenX, mesh.seenY);
    final _Camera(:isVerticalAxis, :flipOrigin, :mirrored) = camera;
    final flatSign = (isVerticalAxis != flipOrigin) != mirrored ? 1.0 : -1.0;
    final shown = <_Shown>[];
    for (var i = 0; i < slices.n; i++) {
      final (first, last) = (mesh.triangleFirst[i], mesh.triangleFirst[i + 1]);
      final pieces = mesh.pieces[i];
      if (pieces != null) {
        final (:above, :onTop, :onTopFirst) = pieces;
        // Rounding can leave a piece's corners without area while points
        // inside the slice lie a hair across the top from them: its triangles
        // lie on the top, and are drawn with the other piece.
        final aboveHolds = above.length >= 3 * _perCorner;
        final onTopHolds = onTop.length >= 3 * _perCorner;
        for (final (outline, from, to, isOnTop) in [
          if (aboveHolds) (above, first, onTopHolds ? onTopFirst : last, false),
          if (onTopHolds) (onTop, aboveHolds ? onTopFirst : first, last, true),
        ]) {
          final corners = outline.length ~/ _perCorner;
          var area = 0.0;
          for (var c = 0; c < corners; c++) {
            final p = _perCorner * c, q = _perCorner * ((c + 1) % corners);
            area +=
                outline[p + 3] * outline[q + 4] -
                outline[q + 3] * outline[p + 4];
          }
          shown.add((
            slice: i,
            from: from,
            to: to,
            outline: outline,
            onTop: isOnTop,
            seenBack: area * flatSign < 0,
          ));
        }
        continue;
      }
      final from = mesh.cornerFirst[i], to = mesh.cornerFirst[i + 1];
      if (to - from < 3) continue;
      var area = 0.0;
      var hidden = directions[i] > math.pi;
      for (var c = from; c < to; c++) {
        final p = mesh.corners[c], q = mesh.corners[c + 1 < to ? c + 1 : from];
        area += seenX[p] * seenY[q] - seenX[q] * seenY[p];
        hidden = hidden && book.hides(frame.bookSides[p]);
      }
      if (hidden) continue;
      shown.add((
        slice: i,
        from: first,
        to: last,
        outline: null,
        onTop: false,
        seenBack: area * flatSign < 0,
      ));
    }
    return shown;
  }

  /// Which points are at corners of triangles the book cuts ([_Book.cuts]),
  /// of the slices turned more than half a turn: 1 for those.
  static Uint8List _cornersCutByBook(_Frame frame, List<_Shown> shown) {
    final _Frame(:directions, :mesh, :book) = frame;
    final cutCorners = Uint8List(mesh.count);
    final triangles = mesh.triangles.list;
    for (final (:slice, :from, :to, outline: _, onTop: _, seenBack: _)
        in shown) {
      if (directions[slice] <= math.pi) continue;
      for (var v = from; v < to; v += 3) {
        final p = triangles[v], q = triangles[v + 1], r = triangles[v + 2];
        if (book.cuts(
          frame.bookSides[p] | frame.bookSides[q] | frame.bookSides[r],
        )) {
          cutCorners
            ..[p] = 1
            ..[q] = 1
            ..[r] = 1;
        }
      }
    }
    return cutCorners;
  }

  /// Each point's shading on the front and the back of [mesh], by how much
  /// less it faces the [lamp] than flat paper, its colour ([_Shades.shadeOf]),
  /// and whether each side is dark enough to draw anywhere; none of it where
  /// there is no [shading].
  _Shades _shades(_SliceMesh mesh, PageTurnLamp lamp, {required bool shading}) {
    final count = mesh.count;
    final opacity = style.shadowOpacity;
    final backImage = this.backImage;
    final darkness = shading
        ? [Float64List(count), Float64List(count)]
        : const <Float64List>[];
    final colours = shading
        ? [Int32List(count), Int32List(count)]
        : const <Int32List>[];
    final dark = [false, false];
    // The shadow's colour as dark as [shade], over the paper's image, or on
    // the side without one ([plain]) over its plain colour. Only the alpha
    // byte changes, so each one's blend is worked out once ([plainShades]).
    final shadowRgb = style.shadowColor.toARGB32() & 0xFFFFFF;
    final plainShades = List<int?>.filled(256, null);
    int shadeOf(double shade, {required bool plain}) {
      final alpha = (shade * 255).round() & 0xFF;
      final colour = alpha << 24 | shadowRgb;
      if (!plain) return colour;
      final background = style.backgroundColor;
      return plainShades[alpha] ??= Color.alphaBlend(
        Color(colour),
        background.withValues(alpha: 1),
      ).withValues(alpha: background.a).toARGB32();
    }

    if (shading) {
      final (y, z, ny, nz) = (mesh.y, mesh.z, mesh.normalY, mesh.normalZ);
      for (final side in const [0, 1]) {
        final sign = side == 0 ? 1.0 : -1.0;
        final plain = side == 1 && backImage == null;
        for (var k = 0; k < count; k++) {
          final lit = lamp.facing(y[k], z[k], ny[k] * sign, nz[k] * sign);
          final shade = opacity * PageTurnConstants.shadingStrength * (1 - lit);
          dark[side] =
              dark[side] || shade > PageTurnConstants.leastShadowDarkness;
          darkness[side][k] = shade;
          colours[side][k] = shadeOf(shade, plain: plain);
        }
      }
    }
    return (darkness: darkness, colours: colours, dark: dark, shadeOf: shadeOf);
  }

  /// Each side's image as laid over the page as [camera] sees it: its
  /// shader, its length and breadth in pixels, and whether it starts at the
  /// hinge. The back runs the other way, so it reads correctly once the page
  /// has turned 180°.
  List<_Laid> _laidImages(_Camera camera) {
    final backImage = this.backImage;
    final _Camera(:isVerticalAxis, :flipOrigin) = camera;
    return [
      for (final (face, fromHinge) in [
        (image, !flipOrigin),
        if (backImage != null) (backImage, flipOrigin),
      ])
        (
          shader: ImageShader(
            face,
            TileMode.clamp,
            TileMode.clamp,
            Matrix4.identity().storage,
            filterQuality: FilterQuality.medium,
          ),
          length: (isVerticalAxis ? face.height : face.width).toDouble(),
          breadth: (isVerticalAxis ? face.width : face.height).toDouble(),
          fromHinge: fromHinge,
        ),
    ];
  }

  /// Writes the flat point ([a], [s])'s spot in the image [laid] to [out] at
  /// [at], as [camera] lays it over the page.
  static void _spotInto(
    _Laid laid,
    _Camera camera,
    double a,
    double s,
    Float32List out,
    int at,
  ) {
    final (:length, :breadth, :fromHinge, shader: _) = laid;
    final _Camera(:isVerticalAxis, :mirrored, :width) = camera;
    final along = (fromHinge ? s : 1 - s) * length;
    final across = (mirrored ? width - a : a) / width * breadth;
    out[at] = isVerticalAxis ? across : along;
    out[at + 1] = isVerticalAxis ? along : across;
  }

  /// Draws the pieces [shown] of [frame] on [canvas] in the painting order
  /// [drawn], each run of them seen from the same side drawn together, in as
  /// few draws as its vertices fit in ([PageTurnTriangles.maxVertices]): each
  /// triangle with the image [laid] over it and, where that side of the page
  /// is dark enough to draw anywhere, its shading ([shades]) over the image
  /// where the image has paper (a back without an image: its plain colour,
  /// shaded, where the front's image has paper). The triangles the book
  /// hides part of are cut as [_Book] says, those with corners the book cuts
  /// ([cutCorners]) take the corners it puts on their edges, and each part of
  /// a piece of a slice cut in two is cut down to the piece's side of each
  /// cut.
  void _drawPieces(
    Canvas canvas,
    _Frame frame,
    List<_Shown> shown,
    List<PageTurnPaintedPiece> drawn,
    Uint8List cutCorners,
    _Shades shades,
    List<_Laid> laid,
  ) {
    final _Frame(:camera, :directions, :mesh, :book) = frame;
    final (count, seenX, seenY) = (mesh.count, mesh.seenX, mesh.seenY);
    final (:darkness, :colours, :dark, :shadeOf) = shades;
    final backImage = this.backImage;
    final triangles = mesh.triangles.list;

    // Each point's spot in each side's image, two numbers a point.
    Float32List spotsIn(int side) {
      final spots = Float32List(2 * count);
      for (var k = 0; k < count; k++) {
        _spotInto(laid[side], camera, mesh.a[k], mesh.s[k], spots, 2 * k);
      }
      return spots;
    }

    late final frontSpots = spotsIn(0);
    late final backSpots = spotsIn(1);
    // The plain colour at every point, for a back without an image that is
    // not shaded.
    late final plainColours = Int32List(count)
      ..fillRange(0, count, shadeOf(0, plain: true));

    final batch = PageTurnTriangles(
      seenX,
      seenY,
      count,
      corners: mesh.triangles.length,
    );
    // Working space for the triangles cut ([PageTurnPolygon.cut]): a
    // triangle, its outline with the corners the book puts on its edges, the
    // parts kept, and a part fanned from its middle.
    final triangle = PageTurnPolygon();
    final outline = PageTurnPolygon();
    final keptA = PageTurnPolygon(), keptB = PageTurnPolygon();
    final fan = PageTurnPolygon();
    for (var d = 0; d < drawn.length; d++) {
      final (:piece, :cuts) = drawn[d];
      final (:slice, :from, :to, :seenBack, outline: _, onTop: _) =
          shown[piece];
      final side = seenBack ? 1 : 0;
      final plain = seenBack && backImage == null;
      final shaded = dark[side];
      // A back without an image is cut from the front's: plain paper wherever
      // the front's image has paper.
      final cutFrom = laid[plain ? 0 : side];
      final spots = seenBack && !plain ? backSpots : frontSpots;
      final sideColours = shaded
          ? colours[side]
          : plain
          ? plainColours
          : null;

      // Draws the triangles added so far, all seen from this side. The
      // picture recorded keeps what it draws from, so the vertices and, once
      // every slice is drawn, the shaders are released here.
      void draw() {
        if (batch.isEmpty) return;
        final vertices = batch.vertices(coloured: sideColours != null);
        canvas.drawVertices(
          vertices,
          // Where the image has paper: a back without an image in its plain
          // colours, any other side as its image with the shading's colours
          // over it, if it has any.
          plain
              ? BlendMode.dstIn
              : shaded
              ? BlendMode.dstATop
              : BlendMode.srcOver,
          Paint()..shader = cutFrom.shader,
        );
        vertices.dispose();
        batch.clear();
      }

      // Adds [polygon] as seen, fanned from its first corner.
      void addPolygon(PageTurnPolygon polygon) {
        final cornerSpots = Float32List(2 * polygon.length);
        for (var c = 0; c < polygon.length; c++) {
          _spotInto(
            cutFrom,
            camera,
            polygon.a(c),
            polygon.s(c),
            cornerSpots,
            2 * c,
          );
        }
        void corner(int c) {
          final (x, y) = camera.seen(polygon.x(c), polygon.y(c), polygon.z(c));
          // A side that is not shaded has no darkness at any point.
          final colour = sideColours == null
              ? 0
              : shadeOf(polygon.d(c), plain: plain);
          batch.add(x, y, colour, cornerSpots[2 * c], cornerSpots[2 * c + 1]);
        }

        for (var c = 1; c + 1 < polygon.length; c++) {
          if (!batch.hasRoom(3)) draw();
          corner(0);
          corner(c);
          corner(c + 1);
        }
      }

      final keep = [for (final cut in cuts) camera.planeOf(cut)];
      // [part] cut down to the piece's side of each cut.
      PageTurnPolygon kept(PageTurnPolygon part) {
        for (final plane in keep) {
          final into = identical(part, keptA) ? keptB : keptA;
          part.cut(plane, into);
          part = into;
        }
        return part;
      }

      final behind = directions[slice] > math.pi;
      for (var v = from; v < to; v += 3) {
        final p = triangles[v], q = triangles[v + 1], r = triangles[v + 2];
        var cutByBook = false;
        if (behind) {
          final sides =
              frame.bookSides[p] | frame.bookSides[q] | frame.bookSides[r];
          if (book.hides(sides)) continue;
          cutByBook = book.cuts(sides);
        }
        if (!cutByBook &&
            keep.isEmpty &&
            cutCorners[p] + cutCorners[q] + cutCorners[r] < 2) {
          if (!batch.hasRoom(3)) draw();
          batch.addPoints(p, q, r, sideColours, spots);
          continue;
        }
        final ends = [p, q, r];
        triangle.clear();
        for (final k in ends) {
          triangle.add(
            mesh.x[k],
            mesh.y[k],
            mesh.z[k],
            mesh.a[k],
            mesh.s[k],
            shaded ? darkness[side][k] : 0,
          );
        }
        if (cutByBook) {
          for (final part in book.partsOutside(triangle)) {
            addPolygon(kept(part));
          }
          continue;
        }
        outline.clear();
        for (var c = 0; c < 3; c++) {
          outline.addCorner(triangle, c);
          if (cutCorners[ends[c]] & cutCorners[ends[(c + 1) % 3]] != 0) {
            book.addPointsOn(triangle, c, (c + 1) % 3, outline);
          }
        }
        final part = kept(outline);
        if (outline.length > 3 && part.length > 2) {
          fan
            ..clear()
            ..addMiddle(part);
          for (var c = 0; c < part.length; c++) {
            fan.addCorner(part, c);
          }
          fan.addCorner(part, 0);
          addPolygon(fan);
        } else {
          addPolygon(part);
        }
      }
      if (d + 1 < drawn.length &&
          shown[drawn[d + 1].piece].seenBack == seenBack) {
        continue;
      }
      draw();
    }
  }

  /// Paints the page's shadow on the surfaces under it, before the page: the
  /// stack's top over the page's place and, beyond the hinge, the surface the
  /// page lands on where it is seen beside the stack, each the page's width
  /// across and [PageTurnConstants.shadowReach] page lengths out.
  ///
  /// The paper above each surface, on its side of the hinge, casts its shadow
  /// from the [lamp] ([PageTurnLamp.fall]). Each part of the paper casts the
  /// alpha of its side the lamp sees, with a plain reverse taking the front's
  /// outline: a shadow is the paper as the lamp sees it, as the page drawn is
  /// the paper as the camera sees it.
  /// Its triangles retain their flat image coordinates through clipping and
  /// projection. Paper at the surface does not cast a shadow on itself.
  /// A triangle edge-on to the lamp in a row is cast as its two sides of
  /// that row, where its shadow folds over.
  ///
  /// Each surface's shadow is composited at full coverage in a layer of its
  /// own, then drawn at the shadow's opacity, clipped to the receiving
  /// surface. Paper casts its shadow blurred by its height above the surface
  /// ([PageTurnShadowBlurs]): the shadow is drawn at each height it is
  /// blurred at, with that height's blur; paper is cut where it crosses one,
  /// and paper between two of them casts its shadow at both, the more at the
  /// nearer, the draws adding up to the layer's coverage. With no height
  /// above the surface, as at a blur radius of 0, the paper is cast once,
  /// sharp, and none of it is cut or shared.
  /// With [PageTurnStyle.shadowBeyondPage], the shadow can also fall as far
  /// again past the sides of both and the far end of the stack's top.
  void _paintSurfaceShadow(
    Canvas canvas,
    _SliceMesh mesh,
    _Camera camera,
    PageTurnLamp lamp,
  ) {
    final slices = mesh.slices;
    final width = slices.width;
    const reach = PageTurnConstants.shadowReach;
    const least = PageTurnConstants.shadowTouchTolerance;
    final height = lamp.height;

    // The surfaces, each running (ey, ez) from the hinge: the stack's top, and
    // the landing surface while the camera sees it beside the stack. A point
    // (x, y, z) is riseY·y + riseZ·z above each. The paper casting a shadow
    // on each is kept between planes (cx, cy, cz, c), where cx·x + cy·y +
    // cz·z + c is at least 0: its side of the hinge, at least the contact
    // tolerance above it, and on the landing surface within its reach.
    final angle = completionAngle * math.pi / 180;
    final cos = math.cos(angle), sin = math.sin(angle);
    final surfaces = [
      (
        ey: 1.0,
        ez: 0.0,
        onTop: true,
        riseY: 0.0,
        riseZ: 1.0,
        bounds: [(0.0, 1.0, 0.0, 0.0), (0.0, 0.0, 1.0, -least)],
      ),
      if (PageTurnConstants.cameraDistance * cos <
          PageTurnConstants.cameraAlong * sin)
        (
          ey: cos,
          ez: sin,
          onTop: false,
          riseY: sin,
          riseZ: -cos,
          bounds: [
            (0.0, -1.0, 0.0, 0.0),
            (0.0, sin, -cos, -least),
            (0.0, height - reach * sin, reach * cos, -height * reach * cos),
          ],
        ),
    ];

    final colour = style.shadowColor.withValues(
      alpha: style.shadowOpacity * PageTurnConstants.surfaceShadowStrength,
    );
    // The shadow at each height is drawn with its paper paint, and each
    // surface's layer with the layer paint, at the shadow's opacity: of a
    // layer's colour only the opacity counts.
    final PageTurnShadowBlurs(:heights, :papers, :layer) = shadowBlurs;
    layer.color = colour;
    final laid = _laidImages(camera);
    final (lyingX, lyingY, lyingZ) = (mesh.lyingX, mesh.lyingY, mesh.lyingZ);
    final triangles = mesh.lyingTriangles.list;
    final triangleFirst = mesh.lyingTriangleFirst;
    // Working space for cutting the paper ([PageTurnPolygon.cut]): a
    // triangle, the polygon a cut puts the part kept into, the two swapped
    // after each cut, and the triangle's side beyond where it is edge-on to
    // the lamp.
    var part = PageTurnPolygon();
    var into = PageTurnPolygon();
    final side = PageTurnPolygon();
    // And for cutting a polygon at the heights it crosses, made once one
    // does: the piece below a height, and what is above it, in turn in two
    // polygons.
    late final piece = PageTurnPolygon();
    late final above = PageTurnPolygon(), beyond = PageTurnPolygon();
    // The shadows' triangles for one draw of each side's image at each
    // height, made once paper casts there: every corner a vertex of its own
    // in the shadow's colour and a corner's spot in the image. Plain paper
    // also takes the opacity of its colour. The layer takes their coverage
    // alike in any order, so each image's triangles at a height are drawn
    // together.
    final batches = List<PageTurnTriangles?>.filled(
      laid.length * heights.length,
      null,
    );
    PageTurnTriangles batchOf(int face, int at) =>
        batches[face * heights.length + at] ??= PageTurnTriangles(
          Float64List(0),
          Float64List(0),
          0,
        );
    final opaque = colour.withValues(alpha: 1).toARGB32();
    final plain = colour.withValues(alpha: style.backgroundColor.a).toARGB32();
    final spot = Float32List(2);
    for (final (:ey, :ez, :onTop, :riseY, :riseZ, :bounds) in surfaces) {
      // Where the camera sees the point [along] the surface from the hinge,
      // [across] the page.
      Offset seenOn(double across, double along) {
        final (seenX, seenY) = camera.seen(across, along * ey, along * ez);
        return Offset(seenX, seenY);
      }

      // How far [polygon]'s corner [k] is above the surface.
      double rise(PageTurnPolygon polygon, int k) =>
          riseY * polygon.y(k) + riseZ * polygon.z(k);

      // The layer opens once there is something to draw, and each finished
      // batch is drawn into it and its vertices released.
      var opened = false;
      // Draws the triangles of the image of side [face] at height [at], with
      // the height's blur.
      void take(int face, int at) {
        final batch = batches[face * heights.length + at];
        if (batch == null || batch.isEmpty) return;
        if (!opened) {
          canvas.save();
          final beside = style.shadowBeyondPage ? reach : 0.0;
          final far = onTop ? reach + beside : reach;
          if (onTop) {
            canvas.clipRect(
              Rect.fromPoints(seenOn(-beside, 0), seenOn(width + beside, far)),
            );
          } else {
            canvas.clipPath(
              Path()..addPolygon([
                seenOn(-beside, 0),
                seenOn(width + beside, 0),
                seenOn(width + beside, far),
                seenOn(-beside, far),
              ], true),
            );
          }
          canvas.saveLayer(null, layer);
          opened = true;
        }
        final paper = papers[at]..shader = laid[face].shader;
        final vertices = batch.vertices(coloured: true);
        canvas.drawVertices(vertices, BlendMode.dstIn, paper);
        // The paint is kept for frames to come, and the image is this
        // frame's.
        paper.shader = null;
        vertices.dispose();
        batch.clear();
      }

      // How much of its [alpha] [polygon]'s corner [k], at or above height
      // [at], casts at the next height up: the more the nearer it is to it,
      // and none above the highest.
      int upOf(PageTurnPolygon polygon, int k, int at, int alpha) {
        if (at + 1 == heights.length) return 0;
        final (bottom, top) = (heights[at], heights[at + 1]);
        final share = (rise(polygon, k) - bottom) / (top - bottom);
        return (alpha * share.clamp(0.0, 1.0)).round();
      }

      // Adds [polygon]'s corner [k], at or above height [at], where the lamp
      // casts it on the surface, at its spot in the image of side [face], in
      // [ink]: to [upper], the next height's triangles, with its share of
      // the alpha there ([upOf]), and to [lower], the height's own, with the
      // rest of it.
      void addCorner(
        PageTurnPolygon polygon,
        int k,
        int face,
        int at,
        int ink,
        PageTurnTriangles lower,
        PageTurnTriangles? upper,
      ) {
        final seen = seenOn(
          polygon.x(k),
          lamp.fall(polygon.y(k), polygon.z(k), ey, ez),
        );
        _spotInto(laid[face], camera, polygon.a(k), polygon.s(k), spot, 0);
        final (x, y, u, v) = (seen.dx, seen.dy, spot[0], spot[1]);
        final up = upOf(polygon, k, at, ink >>> 24);
        upper?.add(x, y, ink & 0xFFFFFF | up << 24, u, v);
        lower.add(x, y, ink - (up << 24), u, v);
      }

      // Adds the shadow of the [polygon], which lies at or above height [at]
      // and below the next, fanned from its first corner: at that height and,
      // where there is one, the next ([addCorner]).
      void cast(PageTurnPolygon polygon, int face, int at, int ink) {
        if (polygon.length < 3) return;
        final lower = batchOf(face, at);
        final upper = at + 1 < heights.length ? batchOf(face, at + 1) : null;
        for (var c = 1; c + 1 < polygon.length; c++) {
          if (!lower.hasRoom(3)) take(face, at);
          if (upper != null && !upper.hasRoom(3)) take(face, at + 1);
          addCorner(polygon, 0, face, at, ink, lower, upper);
          addCorner(polygon, c, face, at, ink, lower, upper);
          addCorner(polygon, c + 1, face, at, ink, lower, upper);
        }
      }

      // Adds the shadow of the [polygon], which is nowhere edge-on to the
      // lamp: the coverage of its paper's back where the lamp sees the back
      // ([litBack]), and otherwise of its front. Where there are heights above
      // the surface, it is cast from the height under its lowest corner, in
      // pieces cut at each height it crosses up to its highest.
      void add(PageTurnPolygon polygon, {required bool litBack}) {
        final face = litBack && backImage != null ? 1 : 0;
        final ink = litBack && backImage == null ? plain : opaque;
        if (polygon.length < 3 || (ink >>> 24) == 0) return;
        var at = 0;
        var rest = polygon;
        if (heights.length > 1) {
          var lowest = double.infinity, highest = double.negativeInfinity;
          for (var k = 0; k < polygon.length; k++) {
            final corner = rise(polygon, k);
            lowest = math.min(lowest, corner);
            highest = math.max(highest, corner);
          }
          while (at + 1 < heights.length && heights[at + 1] <= lowest) {
            at++;
          }
          var spare = above;
          while (at + 1 < heights.length && heights[at + 1] < highest) {
            rest.cut((0, -riseY, -riseZ, heights[at + 1]), piece, spare);
            cast(piece, face, at++, ink);
            (rest, spare) = (spare, identical(spare, above) ? beyond : above);
          }
        }
        cast(rest, face, at, ink);
      }

      for (var i = 0; i < slices.n; i++) {
        if (triangleFirst[i] == triangleFirst[i + 1]) continue;
        final (nx, ny, nz) = slices.sliceNormal(i);
        for (var v = triangleFirst[i]; v < triangleFirst[i + 1]; v += 3) {
          // The triangle as its paper lies, each corner with its flat point;
          // a corner's darkness is not read.
          part.clear();
          for (var c = v; c < v + 3; c++) {
            final k = triangles[c];
            part.add(lyingX[k], lyingY[k], lyingZ[k], mesh.a[k], mesh.s[k], 0);
          }
          for (final bound in bounds) {
            part.cut(bound, into);
            (part, into) = (into, part);
          }
          if (part.length < 3) continue;
          // The lamp, from its line over the hinge in the row of a point (x,
          // y, z) of the slice's plane, sees the plane's back where
          // ny·(0 − y) + nz·(height − z), which is nx·(x − edgeOn) in the
          // plane, is below 0. So the side the lamp sees changes only where
          // the plane meets the lamp's line, and there the paper's shadow has
          // no width. The two sides of that line are cast apart, unless the
          // plane runs along it.
          if (nx != 0) {
            final edgeOn =
                part.x(0) + (ny * part.y(0) + nz * (part.z(0) - height)) / nx;
            part.cut((1, 0, 0, -edgeOn), into, side);
            (part, into) = (into, part);
            add(side, litBack: nx > 0);
            add(part, litBack: nx < 0);
          } else {
            add(part, litBack: nz * (height - part.z(0)) - ny * part.y(0) < 0);
          }
        }
      }

      for (var face = 0; face < laid.length; face++) {
        for (var at = 0; at < heights.length; at++) {
          take(face, at);
        }
      }
      if (opened) {
        canvas
          ..restore()
          ..restore();
      }
    }
    for (final (:shader, length: _, breadth: _, fromHinge: _) in laid) {
      shader.dispose();
    }
  }

  /// The [shown] pieces in the order they are painted in, so that paper
  /// nearer the camera covers paper behind it, each with the cuts that keep
  /// the part of it painted there (none for a whole piece).
  ///
  /// Straight, the slices are level strips seen from above, painted whole
  /// from the lowest to the highest by their middle height. Leaned, they are
  /// ordered by [PageTurnDepthOrder], whose measure of distance is the angle
  /// about the held spot's line ([LeanSlices.heldLine]) from the camera's
  /// side: every slice line lies in a plane through that line, so the angle
  /// grows along any line of sight and each slice spans the angles of its
  /// lines and corners. Slices with no fold between them, and the paper on
  /// the stack's top, each lie in one plane: a flat group.
  List<PageTurnPaintedPiece> _paintingOrder(
    List<_Shown> shown,
    _SliceMesh mesh,
    Float64List directions,
  ) {
    final count = shown.length;
    final slices = mesh.slices, x = mesh.x, y = mesh.y, z = mesh.z;
    // Each piece's corners, one piece's after another's: piece d's from
    // first[d] up to first[d + 1], each [_perCorner] numbers: where it lies
    // (across, along and up) and where the camera sees it on the canvas.
    final first = Int32List(count + 1);
    for (var d = 0; d < count; d++) {
      final (:slice, :outline, from: _, to: _, onTop: _, seenBack: _) =
          shown[d];
      first[d + 1] =
          first[d] +
          (outline == null
              ? mesh.cornerFirst[slice + 1] - mesh.cornerFirst[slice]
              : outline.length ~/ _perCorner);
    }
    final corners = Float64List(_perCorner * first[count]);
    for (var d = 0; d < count; d++) {
      final (:slice, :outline, from: _, to: _, onTop: _, seenBack: _) =
          shown[d];
      if (outline != null) {
        corners.setAll(_perCorner * first[d], outline);
        continue;
      }
      for (var c = first[d]; c < first[d + 1]; c++) {
        final k = mesh.corners[mesh.cornerFirst[slice] + c - first[d]];
        final at = _perCorner * c;
        corners
          ..[at] = x[k]
          ..[at + 1] = y[k]
          ..[at + 2] = z[k]
          ..[at + 3] = mesh.seenX[k]
          ..[at + 4] = mesh.seenY[k];
      }
    }
    if (!slices.leans) {
      // A piece is flat, each strip level along its lines, so its lowest and
      // highest points are among its corners.
      final height = Float64List(count);
      for (var d = 0; d < count; d++) {
        var lowest = double.infinity, highest = double.negativeInfinity;
        for (var c = first[d]; c < first[d + 1]; c++) {
          lowest = math.min(lowest, corners[_perCorner * c + 2]);
          highest = math.max(highest, corners[_perCorner * c + 2]);
        }
        height[d] = (lowest + highest) / 2;
      }
      final order = [for (var d = 0; d < count; d++) d]
        ..sort((p, q) => height[p].compareTo(height[q]));
      return [for (final d in order) (piece: d, cuts: const <PageTurnCut>[])];
    }

    // The ways square to the held spot's line, each a unit long: u toward the
    // camera, square to the line, and v square to both.
    final (:point, :direction) = slices.heldLine;
    final (ax, ay, az) = point;
    final (ex, ey, ez) = direction;
    final cameraX = slices.width / 2;
    const cameraY = PageTurnConstants.cameraAlong;
    const cameraZ = PageTurnConstants.cameraDistance;
    final toCamera =
        (cameraX - ax) * ex + (cameraY - ay) * ey + (cameraZ - az) * ez;
    var ux = cameraX - ax - toCamera * ex;
    var uy = cameraY - ay - toCamera * ey;
    var uz = cameraZ - az - toCamera * ez;
    final uLength = math.sqrt(ux * ux + uy * uy + uz * uz);
    ux /= uLength;
    uy /= uLength;
    uz /= uLength;
    final vx = ey * uz - ez * uy,
        vy = ez * ux - ex * uz,
        vz = ex * uy - ey * ux;

    // The point (px, py, pz)'s offset from the held spot's line, along u and
    // along v: how far it is from the line, and its angle about it.
    (double, double) offset(double px, double py, double pz) {
      final (dx, dy, dz) = (px - ax, py - ay, pz - az);
      return (dx * ux + dy * uy + dz * uz, dx * vx + dy * vy + dz * vz);
    }

    double fromLine(int k) {
      final (alongU, alongV) = offset(x[k], y[k], z[k]);
      return math.sqrt(alongU * alongU + alongV * alongV);
    }

    // Each piece's nearest and furthest angle: a whole slice's from its lines'
    // far ends and the page's corners on it, a part's from its corners.
    final near = Float64List(count), far = Float64List(count);
    final angles = <double>[];
    void addAngle(double px, double py, double pz) {
      final (alongU, alongV) = offset(px, py, pz);
      if (math.sqrt(alongU * alongU + alongV * alongV) <=
          PageTurnConstants.axisTolerance) {
        return;
      }
      angles.add(math.atan2(alongV, alongU));
    }

    void addPoint(int k) => addAngle(x[k], y[k], z[k]);

    for (var d = 0; d < count; d++) {
      final i = shown[d].slice;
      angles.clear();
      if (shown[d].outline != null) {
        for (var c = first[d]; c < first[d + 1]; c++) {
          final at = _perCorner * c;
          addAngle(corners[at], corners[at + 1], corners[at + 2]);
        }
      } else {
        for (final line in [i, i + 1]) {
          if (line >= slices.n) continue;
          final from = mesh.lineFirst[line], to = mesh.lineFirst[line + 1] - 1;
          if (to < from) continue;
          addPoint(fromLine(from) >= fromLine(to) ? from : to);
        }
        for (var c = mesh.cornerFirst[i]; c < mesh.cornerFirst[i + 1]; c++) {
          if (mesh.corners[c] >= mesh.edgeFirst) addPoint(mesh.corners[c]);
        }
      }
      if (angles.isEmpty) {
        near[d] = far[d] = math.pi;
        continue;
      }
      final (nearest, furthest) = _angleRange(angles);
      near[d] = nearest;
      far[d] = furthest;
    }

    // Each slice's flat group, by the group's first slice; the paper on the
    // stack's top, past every slice's.
    final group = Int32List(slices.n);
    for (var i = 1; i < slices.n; i++) {
      group[i] = directions[i] == directions[i - 1] ? group[i - 1] : i;
    }

    // Each piece's corners on the canvas, with their nearness to the camera:
    // the reciprocal of their depth below it.
    final cornerX = Float64List(first[count]);
    final cornerY = Float64List(first[count]);
    final nearness = Float64List(first[count]);
    for (var c = 0; c < first[count]; c++) {
      final at = _perCorner * c;
      cornerX[c] = corners[at + 3];
      cornerY[c] = corners[at + 4];
      nearness[c] = 1 / (PageTurnConstants.cameraDistance - corners[at + 2]);
    }
    return PageTurnDepthOrder.order(
      x: cornerX,
      y: cornerY,
      w: nearness,
      first: first,
      near: near,
      far: far,
      group: Int32List.fromList([
        for (final piece in shown) piece.onTop ? slices.n : group[piece.slice],
      ]),
    );
  }

  /// The range of a slice's angles about the held spot's line ([angles], from
  /// −π to π, at least one), nearest and furthest from 0 to π: over the
  /// smallest arc of the circle holding them, which reaches 0 if it crosses
  /// the camera's side of the plane through the line and the camera, and π if
  /// it crosses the far side.
  static (double, double) _angleRange(List<double> angles) {
    angles.sort();
    final count = angles.length;
    // The arc is the circle but its widest gap between neighbouring angles.
    var widest = angles.first + 2 * math.pi - angles.last;
    var gap = count - 1;
    for (var k = 0; k + 1 < count; k++) {
      final width = angles[k + 1] - angles[k];
      if (width > widest) {
        widest = width;
        gap = k;
      }
    }
    final start = angles[(gap + 1) % count], end = angles[gap];
    final throughPi = start > end;
    final throughZero = throughPi
        ? start <= 0 || end >= 0
        : start <= 0 && end >= 0;
    var near = math.pi, far = 0.0;
    for (final angle in angles) {
      near = math.min(near, angle.abs());
      far = math.max(far, angle.abs());
    }
    return (throughZero ? 0.0 : near, throughPi ? math.pi : far);
  }

  /// Where the paper at [paperPosition] (0 at the hinge, 1 at the free edge)
  /// is seen at a forward turn's [progress], in page lengths along the page
  /// from the hinge, as [paint] draws a page [pageLength] logical pixels long
  /// with [style], [completionAngle] and [fingerStart]: where the side view's
  /// turns lay it, before any is laid on the stack's top.
  static double paperAlong({
    required double progress,
    required double paperPosition,
    required double pageLength,
    required PageTurnStyle style,
    required double completionAngle,
    required double fingerStart,
  }) {
    final strips = _stripCount(style, pageLength);
    final (:y, :z, directions: _) = stripEnds(
      t: progress * _outOfSight(style, completionAngle, fingerStart, strips),
      curlIntensity: style.curlIntensity,
      completionAngle: completionAngle,
      fingerStart: fingerStart,
      strips: strips,
    );
    final at = paperPosition * strips;
    final i = math.min(strips - 1, at.floor());
    final share = at - i;
    return _seenAlong(y[i], _seenScale(z[i])) * (1 - share) +
        _seenAlong(y[i + 1], _seenScale(z[i + 1])) * share;
  }

  /// How many strips a page [pageLength] logical pixels long is drawn in: one
  /// per segment of [style], but no more than one per logical pixel of its
  /// length, and at least one.
  static int _stripCount(PageTurnStyle style, double pageLength) =>
      math.max(1, math.min(style.segments, pageLength.floor()));

  /// The lean angle, in degrees, [paint] draws at a forward turn's
  /// [progress]. Where the straight page goes out of sight before the turn's
  /// end ([_outOfSight] below 1), the lean eases out over the last
  /// [PageTurnConstants.leanEaseOut] of the turn as [leanAngle]·x(2 − x), x
  /// the share still to go, so the turn ends as the straight one does.
  /// Otherwise it is [leanAngle] all along: every slice ends at the completion
  /// angle, where the page lies as the straight one does at any lean.
  double _drawnLean(double progress, int strips) {
    if (_outOfSight(style, completionAngle, fingerStart, strips) == 1) {
      return leanAngle;
    }
    final left = math.min(1.0, (1 - progress) / PageTurnConstants.leanEaseOut);
    return leanAngle * left * (2 - left);
  }

  /// How far [_outOfSight] steps back from the end of the turn at a time, in
  /// turn progress.
  static const double _outOfSightStep = 1 / 64;

  /// How closely [_outOfSight] finds where the page goes out of sight, in turn
  /// progress.
  static const double _outOfSightPrecision = 1e-4;

  /// [_outOfSight]'s latest answers: enough for several turns animating at
  /// once with different settings.
  static final _outOfSightAnswers =
      _Answers<(double, double, double, int), double>(8);

  /// The turn progress at which the book hides all of the straight page cut
  /// into [strips] strips with [style], [completionAngle] and [fingerStart]
  /// ([_Book.hidesAll]), or 1 where some of it stays in sight to the end.
  /// [paint] and [paperAlong] run the turn only up to it, so a turn that ends
  /// behind the stack ends as its last paper goes out of sight. The answer is
  /// the same at every width, so it is found at 1: stepping back from the end
  /// by [_outOfSightStep], then halving to [_outOfSightPrecision]. The latest
  /// answers are kept, as every frame of a turn asks again.
  static double _outOfSight(
    PageTurnStyle style,
    double completionAngle,
    double fingerStart,
    int strips,
  ) {
    final inputs = (style.curlIntensity, completionAngle, fingerStart, strips);
    return _outOfSightAnswers.of(
      inputs,
      () => _findOutOfSight(style, completionAngle, fingerStart, strips),
    );
  }

  /// Finds [_outOfSight]'s answer.
  static double _findOutOfSight(
    PageTurnStyle style,
    double completionAngle,
    double fingerStart,
    int strips,
  ) {
    final book = _Book(1);
    bool inSight(double t) {
      final (y: _, z: _, :directions) = stripEnds(
        t: t,
        curlIntensity: style.curlIntensity,
        completionAngle: completionAngle,
        fingerStart: fingerStart,
        strips: strips,
      );
      final page = LeanSlices(
        leanAngle: 0,
        fingerAcross: PageTurnInputs.standardFingerAcross,
        fingerStart: fingerStart,
        directions: directions,
        width: 1,
      );
      return !book.hidesAll(page, directions);
    }

    // The flat page at the start of the turn is in sight, so the steps back
    // end there at the latest.
    var unseen = 1.0;
    if (!inSight(unseen)) {
      var seen = unseen - _outOfSightStep;
      while (!inSight(seen)) {
        unseen = seen;
        seen -= _outOfSightStep;
      }
      while (unseen - seen > _outOfSightPrecision) {
        final middle = (seen + unseen) / 2;
        if (inSight(middle)) {
          seen = middle;
        } else {
          unseen = middle;
        }
      }
    }
    return unseen;
  }

  /// How much bigger than its size the camera sees a point at height [z].
  static double _seenScale(double z) =>
      PageTurnConstants.cameraDistance / (PageTurnConstants.cameraDistance - z);

  /// Where the camera sees a point at [y] along the stack, drawn [scale]
  /// times its size, in page lengths along the page from the hinge: where the
  /// camera's line of sight to it crosses the level of the stack's top.
  static double _seenAlong(double y, double scale) =>
      PageTurnConstants.cameraAlong +
      (y - PageTurnConstants.cameraAlong) * scale;

  /// The ends of the page's [strips] strips at turn progress [t] (0: flat on
  /// the stack; 1: turned) with the style's [curlIntensity], the
  /// [completionAngle] in degrees and the [fingerStart], and each strip's
  /// direction.
  ///
  /// [y] runs along the stack away from the hinge and [z] up toward the
  /// viewer, both in page lengths: the flat page lies from y = 0 to y = 1. The
  /// strips are laid end to end, each along the page's direction ψ at its
  /// middle (its entry in [directions], in radians from the flat page), so the
  /// page keeps its length and neighbouring strips meet. At paper position s
  /// (0 at the hinge, 1 at the free edge) the direction is the turn's, changed
  /// by the [fingerModifier] (skipped at the standard finger start). The
  /// turn's direction, with its tuned numbers named as in [PageTurnConstants],
  /// is
  ///
  /// ```
  /// ψ(s) = θ·ρ + R·(1 − (1 − sᵃ)ᵇ) − C·s^countercurlPower
  /// ρ = 1 − (1 − t^hingePace)^(hingeSooner^w)
  ///                                 how far the hinge side has turned
  /// R = m(2π·k·t^rollPace, θ·(1 − ρ))
  ///                                 the roll, hinge side to free edge
  /// C = π·w·m(√i, countercurlCap)·ρ·(1 − t)
  ///                                 the countercurl, at the free edge
  /// k = c·√i / (1 + c·√i), c = rollTightening
  ///                                 how tight the roll gets
  /// a = bendAtStart^(1 − t), b = bendAtEnd^t
  ///                                 where along the page the roll bends
  /// w = (2π − θ) / π                how far the turn is short of a full turn
  /// m(p, q) = (p^−n + q^−n)^(−1/n), n = smoothMinSharpness
  ///                                 the smaller of p and q, without a corner
  /// ```
  ///
  /// with θ the completion angle in radians and i the curl intensity. The page
  /// peels up from its free edge, rolls over the hinge and lies down on the
  /// surface. The hinge side lands at the end at 360° and sooner the smaller
  /// the angle; the roll is tighter the higher the curl intensity, and m keeps
  /// it from turning paper past the surface; a and b move the bend from the
  /// free edge toward the hinge. Short of a full turn, the countercurl bends
  /// the far part back, so the page lands from the hinge out, the free edge
  /// last.
  ///
  /// With a finger start the turn runs on the modifier's clock τ in place of
  /// t, its roll and countercurl are taken at the modifier's curl share v, and
  /// the modifier's arch is added:
  ///
  /// ```
  /// ψ(s) = θ·ρ(τ) + v·(R·(1 − (1 − sᵃ)ᵇ) − C·s^countercurlPower) + arch(s)
  /// ```
  ///
  /// with ρ, R, C, a and b taken at τ. At the standard finger start, τ = t,
  /// v = 1 and there is no arch.
  @visibleForTesting
  static ({Float64List y, Float64List z, Float64List directions}) stripEnds({
    required double t,
    required double curlIntensity,
    required double completionAngle,
    required double fingerStart,
    required int strips,
  }) {
    const sharpness = PageTurnConstants.smoothMinSharpness;
    double smoothMin(num p, num q) => math
        .pow(math.pow(p, -sharpness) + math.pow(q, -sharpness), -1 / sharpness)
        .toDouble();

    final angle = completionAngle * math.pi / 180;
    final shortOfFullTurn = (2 * math.pi - angle) / math.pi;
    final finger = fingerStart == PageTurnInputs.standardFingerStart
        // No arch at the standard finger start.
        ? (clock: t, curlShare: 1.0, arch: (double s) => 0.0)
        : fingerModifier(t: t, fingerStart: fingerStart, angle: angle);
    final clock = finger.clock;
    final rootCurl =
        PageTurnConstants.rollTightening * math.sqrt(curlIntensity);
    final tightness = rootCurl / (1 + rootCurl);
    final turned = hingeTurned(clock, shortOfFullTurn);
    final roll =
        finger.curlShare *
        smoothMin(
          2 * math.pi * tightness * math.pow(clock, PageTurnConstants.rollPace),
          angle * (1 - turned),
        );
    final countercurl =
        finger.curlShare *
        math.pi *
        shortOfFullTurn *
        smoothMin(math.sqrt(curlIntensity), PageTurnConstants.countercurlCap) *
        turned *
        (1 - clock);
    final a = math.pow(PageTurnConstants.bendAtStart, 1 - clock);
    final b = math.pow(PageTurnConstants.bendAtEnd, clock);
    double psi(double s) =>
        angle * turned +
        roll * (1 - math.pow(1 - math.pow(s, a), b)) -
        countercurl * math.pow(s, PageTurnConstants.countercurlPower) +
        finger.arch(s);

    final y = Float64List(strips + 1), z = Float64List(strips + 1);
    final directions = Float64List(strips);
    for (var i = 0; i < strips; i++) {
      final direction = directions[i] = psi((i + 0.5) / strips);
      y[i + 1] = y[i] + math.cos(direction) / strips;
      z[i + 1] = z[i] + math.sin(direction) / strips;
    }
    return (y: y, z: z, directions: directions);
  }

  @override
  bool shouldRepaint(PageTurnPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.direction != direction ||
      oldDelegate.edge != edge ||
      oldDelegate.completionAngle != completionAngle ||
      oldDelegate.fingerStart != fingerStart ||
      oldDelegate.image != image ||
      oldDelegate.backImage != backImage ||
      oldDelegate.style != style ||
      oldDelegate.fingerAcross != fingerAcross ||
      oldDelegate.leanAngle != leanAngle;
}

/// The latest answers of a calculation that is asked the same question again
/// and again, by its inputs: up to [kept] of them, the least recently asked
/// for given up first.
final class _Answers<K, V> {
  _Answers(this.kept);

  /// How many answers are kept.
  final int kept;

  final _byInputs = <K, V>{};

  /// The answer for [inputs]: the one kept, or else [work]'s, which is kept.
  V of(K inputs, V Function() work) {
    final known = _byInputs.remove(inputs);
    if (known != null) return _byInputs[inputs] = known;
    final answer = work();
    if (_byInputs.length == kept) _byInputs.remove(_byInputs.keys.first);
    return _byInputs[inputs] = answer;
  }
}

/// A flat piece of the page [PageTurnPainter] draws: a slice, or a part of
/// one ([_SliceMesh.pieces]), by the [slice], its triangles among the mesh's
/// from [from] up to [to], its [outline] as [_SliceMesh.pieces] gives it
/// (null for a whole slice, whose corners are the mesh's), whether it is the
/// slice's paper turned up onto the stack's top ([onTop]), and whether the
/// camera sees its back ([seenBack]).
typedef _Shown = ({
  int slice,
  int from,
  int to,
  Float64List? outline,
  bool onTop,
  bool seenBack,
});

/// What one frame of [PageTurnPainter] draws: the page as the camera sees it
/// ([camera]), the side view's turns ([directions]), the slices they lay and
/// their points and triangles ([mesh]), and the book under the page ([book]).
final class _Frame {
  _Frame(this.camera, this.slices, this.directions, this.mesh)
    : book = _Book(camera.width);

  final _Camera camera;
  final LeanSlices slices;
  final Float64List directions;
  final _SliceMesh mesh;
  final _Book book;

  /// Which of the book's planes each point is outside and inside of
  /// ([_Book.sides]), worked out once a slice the book can hide asks.
  late final bookSides = Uint16List.fromList([
    for (var k = 0; k < mesh.count; k++)
      book.sides(mesh.x[k], mesh.y[k], mesh.z[k]),
  ]);
}

/// Each point's shading on the front and the back ([darkness]) and its
/// colour ([colours]), the colour of a shade ([shadeOf]) on a side with an
/// image or without one ([plain]), and whether each side is dark enough to
/// draw anywhere ([dark]).
typedef _Shades = ({
  List<Float64List> darkness,
  List<Int32List> colours,
  List<bool> dark,
  int Function(double shade, {required bool plain}) shadeOf,
});

/// A side's image as laid over the page: its [shader], its [length] and
/// [breadth] in pixels, and whether it starts at the hinge ([fromHinge]).
typedef _Laid = ({
  ImageShader shader,
  double length,
  double breadth,
  bool fromHinge,
});

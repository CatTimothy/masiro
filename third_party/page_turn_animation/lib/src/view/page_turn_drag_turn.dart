import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter/gestures.dart' show Velocity;

import '../page_turn_drag_progress.dart';
import '../page_turn_edge.dart';
import '../page_turn_inputs.dart';
import '../page_turn_style.dart';
import 'page_turn_drag.dart';

/// How the reader's drag turns a page, from its first move to its end.
///
/// The finger moves by each move's delta, not to its position: Flutter
/// reports a trackpad pan's position offset by the widget's own. The page's
/// size and the drag's settings are read on each move, and what the drag
/// keeps between moves is in shares of the page.
sealed class PageTurnDragTurn {
  PageTurnDragTurn(this.edge, {required this.towardHinge});

  /// The turn of a drag that grips the view at [grip], of the page that lies
  /// flat in the [page] box of the view and turns over [edge] onto the
  /// surface at [completionAngle] with [style]. A drag [towardHinge] that
  /// grips the page holds the paper there, or the free edge within
  /// [freeEdgeGrip] of it ([PageTurnHeldTurn]); any other turns the page
  /// through the drag box ([PageTurnBoxTurn]).
  factory PageTurnDragTurn.begin({
    required PageTurnEdge edge,
    required bool towardHinge,
    required double completionAngle,
    required Rect page,
    required Offset grip,
    required PageTurnStyle style,
    required double freeEdgeGrip,
  }) {
    final onPage = grip - page.topLeft;
    final (along, across) = edge.isVerticalAxis
        ? (onPage.dy / page.height, onPage.dx / page.width)
        : (onPage.dx / page.width, onPage.dy / page.height);
    final fromHinge = edge.requiresCoordinateFlip ? 1 - along : along;
    return towardHinge && fromHinge > 0
        ? PageTurnHeldTurn(
            edge,
            completionAngle: completionAngle,
            fromHinge: fromHinge,
            across: across,
            page: page.size,
            style: style,
            freeEdgeGrip: freeEdgeGrip,
          )
        : PageTurnBoxTurn(edge, towardHinge: towardHinge);
  }

  /// Whether a drag that has moved by [delta] goes away from [edge]: it goes
  /// further away from it than along it.
  static bool goesAwayFrom(PageTurnEdge edge, Offset delta) {
    final first = edge.apart(delta);
    return -first.toward > first.alongHinge.abs();
  }

  /// The edge the page turns over.
  final PageTurnEdge edge;

  /// Whether the drag goes toward [edge], or away from it.
  final bool towardHinge;

  /// The finger start the turn is drawn with
  /// (`PageTurnAnimation.fingerStart`).
  double get fingerStart;

  /// The finger across the turn is drawn with
  /// (`PageTurnAnimation.fingerAcross`).
  double get fingerAcross;

  /// Moves the finger by [delta] logical pixels on a page of [size] turned
  /// with [style], and gives the progress and the lean angle, in degrees,
  /// the drag then gives the turn.
  ({double progress, double leanAngle}) move(
    Offset delta,
    Size size,
    PageTurnDrag settings,
    PageTurnStyle style,
  );

  /// Whether the drag has come far enough for a release that is not a flick
  /// to complete the turn ([PageTurnDrag.dragProgressThreshold]).
  bool hasComeFarEnough(Size size, PageTurnDrag settings);

  /// Whether the turn completes when the finger lets go at [velocity]: a
  /// flick decides by its direction ([PageTurnDrag.flickSpeed]), and
  /// otherwise how far the drag has come does ([hasComeFarEnough]).
  bool completes(Velocity velocity, Size size, PageTurnDrag settings) {
    final toward = edge.apart(velocity.pixelsPerSecond).toward;
    final speed = towardHinge ? toward : -toward;
    return speed.abs() > settings.flickSpeed * _lengthOf(size)
        ? speed > 0
        : hasComeFarEnough(size, settings);
  }

  double _lengthOf(Size size) => edge.isVerticalAxis ? size.height : size.width;

  double _breadthOf(Size size) =>
      edge.isVerticalAxis ? size.width : size.height;
}

/// A drag that turns the page through the drag box, from its free edge: the
/// finger's way through the box, along the page in the drag's direction, sets
/// how far the page is turned. Travel past either end of the box is left out,
/// so the page follows a reversal at once.
final class PageTurnBoxTurn extends PageTurnDragTurn {
  /// Creates the turn of a drag through the drag box.
  PageTurnBoxTurn(super.edge, {required super.towardHinge});

  /// How far the finger has come through the box, in page lengths: from 0 to
  /// [PageTurnDrag.dragBoxFraction].
  double _moved = 0;

  @override
  double get fingerStart => PageTurnInputs.standardFingerStart;

  @override
  double get fingerAcross => PageTurnInputs.standardFingerAcross;

  @override
  ({double progress, double leanAngle}) move(
    Offset delta,
    Size size,
    PageTurnDrag settings,
    PageTurnStyle style,
  ) {
    final toward = edge.apart(delta).toward;
    final come = (towardHinge ? toward : -toward) / _lengthOf(size);
    _moved = (_moved + come).clamp(0.0, settings.dragBoxFraction);
    return (
      progress: settings.dragCurve.transform(_moved / settings.dragBoxFraction),
      leanAngle: PageTurnInputs.standardLeanAngle,
    );
  }

  @override
  bool hasComeFarEnough(Size size, PageTurnDrag settings) =>
      _moved >= settings.dragProgressThreshold * settings.dragBoxFraction;
}

/// A drag toward the hinge that holds the paper it grips, turned with
/// [PageTurnDragProgress] so that paper follows the finger and the page leans
/// toward a pull at a slant, as far as the drag lets it
/// ([PageTurnDrag.maxLeanAngle]).
///
/// Places are shares of the page: from the hinge along the page, 1 at the
/// free edge, and across it from the hinge's start. Where the finger is
/// further from the hinge than the grip, the grip moves out with it, up to
/// the free edge, so the turn starts from wherever the finger starts toward
/// the hinge. The grip moves across the page with it only while the page lies
/// flat: a lifted page keeps its pull along the hinge. Two grips hold paper
/// the finger is not on, which moves faster than the finger
/// ([PageTurnDrag.maxSpeedUp]):
/// - a grip within [PageTurnDrag.freeEdgeGrip] of the free edge while the
///   page lies flat holds the free edge, faster only until it is under the
///   finger;
/// - a grip nearer the hinge than the page turn can hold
///   ([PageTurnInputs.maxFingerStart]) holds the nearest paper it can.
final class PageTurnHeldTurn extends PageTurnDragTurn {
  /// Creates the turn of a drag gripped [fromHinge], above 0, and [across] a
  /// [page] that turns onto the surface at [completionAngle] with [style].
  /// Past the free edge the page lies flat until the finger is over it.
  PageTurnHeldTurn(
    super.edge, {
    required this.completionAngle,
    required double fromHinge,
    required double across,
    required Size page,
    required PageTurnStyle style,
    required double freeEdgeGrip,
  }) : _fingerFromHinge = fromHinge,
       _fingerAcross = across,
       _gripFromHinge = math.min(fromHinge, 1),
       _gripAcross = across,
       _gripsFreeEdge = fromHinge >= 1 - freeEdgeGrip,
       super(towardHinge: true) {
    _mapping = _mappingFor(_lengthOf(page), style);
  }

  /// The angle of the surface the page turns onto
  /// (`PageTurnAnimation.completionAngle`).
  final double completionAngle;

  /// The nearest place to the hinge the page turn can hold.
  static const double _nearestPaper = 1 - PageTurnInputs.maxFingerStart;

  /// The finger's place.
  double _fingerFromHinge, _fingerAcross;

  /// The grip's place: from the hinge above 0 and at most 1.
  double _gripFromHinge, _gripAcross;

  /// Whether the grip is within the drag's [PageTurnDrag.freeEdgeGrip] of the
  /// free edge, as the grip and the drag were while the page last lay flat.
  bool _gripsFreeEdge;

  /// The turn's mapping: made as the drag starts, before the page leaves
  /// flat, so its searches are done before the page moves; and again for each
  /// page length, style and finger start the turn then has.
  late PageTurnDragProgress _mapping;

  PageTurnDragProgress _mappingFor(double length, PageTurnStyle style) =>
      PageTurnDragProgress(
        pageLength: length,
        style: style,
        completionAngle: completionAngle,
        fingerStart: fingerStart,
      );

  /// The progress last given: 0 while the page lies flat, and where the
  /// search for the next one starts.
  double _progress = 0;

  /// Whether the drag holds the free edge from a grip short of it.
  bool get _holdsFreeEdge => _gripsFreeEdge && _gripFromHinge < 1;

  /// The place of the paper held, from the hinge.
  double get _paper =>
      _holdsFreeEdge ? 1 : math.max(_gripFromHinge, _nearestPaper);

  @override
  double get fingerStart => 1 - _paper;

  @override
  double get fingerAcross => _gripAcross.clamp(
    PageTurnInputs.minFingerAcross,
    PageTurnInputs.maxFingerAcross,
  );

  @override
  ({double progress, double leanAngle}) move(
    Offset delta,
    Size size,
    PageTurnDrag settings,
    PageTurnStyle style,
  ) {
    final length = _lengthOf(size);
    final moved = edge.apart(delta);
    _fingerFromHinge -= moved.toward / length;
    _fingerAcross += moved.alongHinge / _breadthOf(size);
    if (_fingerFromHinge > _gripFromHinge) {
      _gripFromHinge = math.min(_fingerFromHinge, 1);
      if (_progress == 0) _gripAcross = _fingerAcross;
    }
    if (_progress == 0) {
      _gripsFreeEdge = _gripFromHinge >= 1 - settings.freeEdgeGrip;
    }
    final pull = _pull(size, settings);
    if (pull == Offset.zero) {
      _progress = 0;
      return (progress: 0, leanAngle: PageTurnInputs.standardLeanAngle);
    }
    if (_mapping.pageLength != length ||
        _mapping.style != style ||
        _mapping.fingerStart != fingerStart) {
      _mapping = _mappingFor(length, style);
    }
    final turn = _mapping.follow(pull, edge: edge, current: _progress);
    _progress = turn.progress;
    return turn;
  }

  @override
  bool hasComeFarEnough(Size size, PageTurnDrag settings) =>
      _pull(size, settings).distance >=
      settings.dragProgressThreshold * _paper * _lengthOf(size);

  /// The pull of the paper held on a page of [size], in logical pixels on
  /// screen: the finger's move from the grip, none of it away from the hinge,
  /// with the way the paper gains on the finger (at most
  /// [PageTurnDrag.maxSpeedUp] times its speed); of a move steeper than
  /// [PageTurnDrag.maxLeanAngle], the part along that lean. The free edge
  /// gains toward the hinge, ever less, until it is under the finger; the
  /// paper nearest the hinge gains in all of its move.
  Offset _pull(Size size, PageTurnDrag settings) {
    var toward =
        math.max(0.0, _gripFromHinge - _fingerFromHinge) * _lengthOf(size);
    if (_holdsFreeEdge && toward > 0) {
      // The free edge gains what it is behind over 2 × behind / (speed-up −
      // 1) of the finger's travel: at the speed-up at first, then evenly
      // slower, until it is under the finger at the finger's speed.
      final behind = (1 - _gripFromHinge) * _lengthOf(size);
      final left = math.max(
        0.0,
        1 - toward * (settings.maxSpeedUp - 1) / (2 * behind),
      );
      toward += behind * (1 - left * left);
    }
    var alongHinge = (_fingerAcross - _gripAcross) * _breadthOf(size);
    final lean = math.atan2(alongHinge, toward) * 180 / math.pi;
    if (lean.abs() > settings.maxLeanAngle) {
      final most = settings.maxLeanAngle * lean.sign * math.pi / 180;
      final along = toward * math.cos(most) + alongHinge * math.sin(most);
      toward = along * math.cos(most);
      alongHinge = along * math.sin(most);
    }
    final alongPage = edge.requiresCoordinateFlip ? toward : -toward;
    final speedUp = _holdsFreeEdge
        ? 1.0
        : math.min(_paper / _gripFromHinge, settings.maxSpeedUp);
    return (edge.isVerticalAxis
            ? Offset(alongHinge, alongPage)
            : Offset(alongPage, alongHinge)) *
        speedUp;
  }
}

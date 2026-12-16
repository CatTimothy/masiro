import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

import '../page_turn_inputs.dart';

/// How the reader's drag turns the pages of a [PageTurnView].
///
/// A drag goes forward, to the next page, or back, to the page before.
/// Forward is toward the side of the edge the pages turn over
/// ([PageTurnView.edge]). A drag goes back if the movement by which the view
/// claims it goes further back than across; any other drag goes forward.
///
/// A drag turns its page in one of two ways. Claimed on the page it turns,
/// it holds the paper under the finger there: the page turns so that paper
/// follows the finger, and leans toward a pull at a slant, as far as
/// [maxLeanAngle]. Claimed within [freeEdgeGrip] of the free edge, it holds
/// the free edge instead. That is a drag forward on the page that turns to
/// the next and, in the book layout, a drag back on the page that faces it.
/// Any other drag turns its page through the drag box, from the page's free
/// edge: a drag back in the single layout, whose page comes from out of
/// sight, and a drag claimed off the page it turns. The box is
/// [dragBoxFraction] of the page's length, and the finger's way through it
/// sets how far the page is turned ([dragCurve]).
///
/// A page let go turns on or falls back: a flick ([flickSpeed]) decides by
/// its direction, and otherwise how far the drag has come does
/// ([dragProgressThreshold]).
///
/// A view checks these settings as it is built, and throws an
/// [ArgumentError] naming one that breaks its rule.
@immutable
class PageTurnDrag {
  /// Creates the settings of the reader's drag.
  const PageTurnDrag({
    this.dragCurve = Curves.linear,
    this.dragBoxFraction = 0.7,
    this.dragProgressThreshold = 0.3,
    this.flickSpeed = 0.1,
    this.freeEdgeGrip = 0,
    this.maxSpeedUp = 2,
    this.maxLeanAngle = PageTurnInputs.maxLeanAngle,
  });

  /// Maps how far the finger has come through the drag box to how far the
  /// page is turned, for a drag that turns the page through the box. The
  /// default turns the page in step with the finger; a curve such as
  /// [Curves.decelerate] turns it ahead. A drag that holds the paper takes no
  /// curve. Does not change when a page let go turns on.
  final Curve dragCurve;

  /// The share of the page's length that a drag through the drag box covers
  /// to turn the page all the way.
  ///
  /// Must be finite and greater than 0. Defaults to 0.7.
  final double dragBoxFraction;

  /// How far a page let go without a flick must have come to turn on: for a
  /// drag that holds the paper, this share of the pull that brings that paper
  /// to the hinge, and for a drag through the drag box, this share of the
  /// box. Short of that the page falls back.
  ///
  /// Must be greater than 0 and at most 1. Defaults to 0.3.
  final double dragProgressThreshold;

  /// The speed of a flick, in page lengths a second. A page let go faster than
  /// this along its length, having moved Flutter's least distance for a fling
  /// along it, is flicked: the way the drag turns it, it turns on however far
  /// it has come, and the other way it falls back.
  ///
  /// Must be finite and greater than 0. Defaults to 0.1.
  final double flickSpeed;

  /// The share of the page's length, in from its free edge, within which a
  /// drag that holds the paper holds the free edge instead of the paper under
  /// the finger. The free edge then moves faster than the finger, at first
  /// [maxSpeedUp] times as fast, slowing evenly to the finger's speed as it
  /// comes under the finger, and follows the finger from there; at a
  /// [maxSpeedUp] of 1 it gains nothing, and stays as far behind the finger
  /// as it started. At a share of 0, a drag holds the free edge only when
  /// claimed on it. Whether a drag holds the free edge is settled while its
  /// page lies flat, by where the drag grips the page and the share the view
  /// has then.
  ///
  /// Must be from 0 to 1. Defaults to 0.
  final double freeEdgeGrip;

  /// How many times the finger's speed the paper a drag holds moves at most,
  /// where that paper is not under the finger:
  /// - the free edge, for a drag claimed within [freeEdgeGrip] of it, which
  ///   starts this much faster and slows to the finger's speed as it comes
  ///   under the finger (at 1, it stays as far behind the finger as it
  ///   started);
  /// - the nearest paper the page turn can hold, for a drag claimed nearer
  ///   the hinge than that ([PageTurnInputs.maxFingerStart]), which moves as
  ///   much faster as brings it to the hinge with the finger, but no more
  ///   than this.
  ///
  /// Must be at least 1; [double.infinity] removes the limit, so the free
  /// edge is under the finger from its first move. Defaults to 2.
  final double maxSpeedUp;

  /// How far a page the drag holds leans toward a pull at a slant, at most:
  /// an angle in degrees from a pull straight toward the hinge, as
  /// [PageTurnAnimation.leanAngle] is. A pull at a steeper slant leans the
  /// page this far, and turns it by the part of the pull that goes that way.
  /// At 0 the page does not lean, and only the part of a pull that goes
  /// toward the hinge turns it.
  ///
  /// Must be from 0 to 90 ([PageTurnInputs.maxLeanAngle]). Defaults to 90, at
  /// which the page leans as far as any pull slants.
  final double maxLeanAngle;

  /// Creates a copy of these settings with the given ones replaced.
  PageTurnDrag copyWith({
    Curve? dragCurve,
    double? dragBoxFraction,
    double? dragProgressThreshold,
    double? flickSpeed,
    double? freeEdgeGrip,
    double? maxSpeedUp,
    double? maxLeanAngle,
  }) {
    return PageTurnDrag(
      dragCurve: dragCurve ?? this.dragCurve,
      dragBoxFraction: dragBoxFraction ?? this.dragBoxFraction,
      dragProgressThreshold:
          dragProgressThreshold ?? this.dragProgressThreshold,
      flickSpeed: flickSpeed ?? this.flickSpeed,
      freeEdgeGrip: freeEdgeGrip ?? this.freeEdgeGrip,
      maxSpeedUp: maxSpeedUp ?? this.maxSpeedUp,
      maxLeanAngle: maxLeanAngle ?? this.maxLeanAngle,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PageTurnDrag &&
        other.dragCurve == dragCurve &&
        other.dragBoxFraction == dragBoxFraction &&
        other.dragProgressThreshold == dragProgressThreshold &&
        other.flickSpeed == flickSpeed &&
        other.freeEdgeGrip == freeEdgeGrip &&
        other.maxSpeedUp == maxSpeedUp &&
        other.maxLeanAngle == maxLeanAngle;
  }

  @override
  int get hashCode => Object.hash(
    dragCurve,
    dragBoxFraction,
    dragProgressThreshold,
    flickSpeed,
    freeEdgeGrip,
    maxSpeedUp,
    maxLeanAngle,
  );

  @override
  String toString() {
    return 'PageTurnDrag('
        'dragCurve: $dragCurve, '
        'dragBoxFraction: $dragBoxFraction, '
        'dragProgressThreshold: $dragProgressThreshold, '
        'flickSpeed: $flickSpeed, '
        'freeEdgeGrip: $freeEdgeGrip, '
        'maxSpeedUp: $maxSpeedUp, '
        'maxLeanAngle: $maxLeanAngle)';
  }
}

/// The check a view makes of its drag's settings.
extension PageTurnDragRules on PageTurnDrag {
  /// Throws an [ArgumentError] naming the first setting that breaks its rule,
  /// checked in this order: `dragBoxFraction`, `dragProgressThreshold`,
  /// `flickSpeed`, `freeEdgeGrip`, `maxSpeedUp`, `maxLeanAngle`.
  void validate() {
    if (!(dragBoxFraction > 0 && dragBoxFraction.isFinite)) {
      throw ArgumentError.value(
        dragBoxFraction,
        'dragBoxFraction',
        'Must be finite and greater than 0.',
      );
    }
    if (!(dragProgressThreshold > 0 && dragProgressThreshold <= 1)) {
      throw ArgumentError.value(
        dragProgressThreshold,
        'dragProgressThreshold',
        'Must be greater than 0 and at most 1.',
      );
    }
    if (!(flickSpeed > 0 && flickSpeed.isFinite)) {
      throw ArgumentError.value(
        flickSpeed,
        'flickSpeed',
        'Must be finite and greater than 0.',
      );
    }
    if (!(freeEdgeGrip >= 0 && freeEdgeGrip <= 1)) {
      throw ArgumentError.value(
        freeEdgeGrip,
        'freeEdgeGrip',
        'Must be from 0 to 1.',
      );
    }
    if (!(maxSpeedUp >= 1)) {
      throw ArgumentError.value(
        maxSpeedUp,
        'maxSpeedUp',
        'Must be at least 1.',
      );
    }
    if (!(maxLeanAngle >= 0 && maxLeanAngle <= PageTurnInputs.maxLeanAngle)) {
      throw ArgumentError.value(
        maxLeanAngle,
        'maxLeanAngle',
        'Must be from 0 to ${PageTurnInputs.maxLeanAngle}.',
      );
    }
  }
}

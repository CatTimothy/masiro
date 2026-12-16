import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'page_turn_constants.dart';
import 'page_turn_edge.dart';
import 'page_turn_inputs.dart';
import 'page_turn_painter.dart';
import 'page_turn_style.dart';

/// Turns a drag on a page into a forward turn's progress, so the spot the
/// finger pressed stays under the finger along the turn.
///
/// The finger presses the page at its finger start, [fingerStart] of the
/// page's length in from the free edge. On each move, give [progressFor] the
/// finger's travel toward the hinge since the drag began, in logical pixels,
/// and set the turn's progress from it:
/// `controller.value = drag.progressFor(travel, current: controller.value)`.
/// When the finger lifts, end the turn as you choose, for example with
/// `controller.animateTo(1)` or `controller.animateBack(0)`. Draw the turn
/// with the same page length, style, completion angle and finger start, and
/// with no curve on the progress. For a turn that leans toward the pull,
/// [follow] takes the finger's move on screen and gives the progress and the
/// lean angle together, and [settlingLean] eases the lean out as the turn
/// settles.
///
/// Until the pressed spot reaches the hinge, over 1 − [fingerStart] page
/// lengths of travel, the progress keeps it under the finger along the turn,
/// the page's lift spread over the first 3% of a page length. Where that would
/// move through the turn faster than the whole turn per sixteenth of a page
/// length of travel, as while the page swings up and the spot rises without
/// moving across the screen, the progress keeps to that pace instead, the
/// spot a little ahead of the finger going in and behind it coming out. Past
/// the hinge, the turn finishes within the next page length of travel.
class PageTurnDragProgress {
  /// Creates the drag progress for a page [pageLength] logical pixels long
  /// along the turn, turned with [style], [completionAngle] and [fingerStart].
  ///
  /// Throws an [ArgumentError] if [pageLength] is not positive and finite, if
  /// [completionAngle] or [fingerStart] is outside its range
  /// ([PageTurnInputs]), or if a setting of [style] is outside its range.
  PageTurnDragProgress({
    required this.pageLength,
    this.style = const PageTurnStyle(),
    this.completionAngle = PageTurnInputs.standardCompletionAngle,
    this.fingerStart = PageTurnInputs.standardFingerStart,
  }) {
    if (!(pageLength > 0 && pageLength.isFinite)) {
      throw ArgumentError.value(
        pageLength,
        'pageLength',
        'Must be positive and finite.',
      );
    }
    PageTurnInputs.validate(
      completionAngle: completionAngle,
      fingerStart: fingerStart,
    );
    style.validate();
    hingeProgress = _findHinge();
    _spreadEnd = _progressAt(
      _spotStart - PageTurnConstants.dragLiftSpread,
      from: 0,
    );
    _arrivalRate = _rateAtHinge();
    _paced = _findPaced();
  }

  /// The page's length along the turn, in logical pixels.
  final double pageLength;

  /// The style the page is turned with.
  final PageTurnStyle style;

  /// {@macro page_turn_animation.completionAngle}
  final double completionAngle;

  /// {@macro page_turn_animation.fingerStart}
  final double fingerStart;

  /// The progress at which the pressed spot is seen at the hinge: the progress
  /// for 1 − [fingerStart] page lengths of travel. 1 if the spot never reaches
  /// the hinge.
  late final double hingeProgress;

  /// Where the pressed spot is before the turn, in page lengths from the
  /// hinge.
  double get _spotStart => 1 - fingerStart;

  /// The progress at the end of the lift's spread
  /// ([PageTurnConstants.dragLiftSpread]), from which the pressed spot follows
  /// the finger.
  late final double _spreadEnd;

  /// How much progress one page length of travel gives as the pressed spot
  /// reaches the hinge.
  late final double _arrivalRate;

  /// The stretches kept to [PageTurnConstants.dragMostPace], in order: each
  /// a run of travels with their progress, joined by straight lines.
  late final List<List<_Travel>> _paced;

  /// The step the search for the hinge takes through the turn's progress,
  /// before narrowing down between the steps either side of it.
  static const double _hingeSearchStep = 1 / 32;

  /// The most steps one search for a progress takes, so that it always ends.
  static const int _maxSteps = 60;

  /// The step at which [_findPaced] samples the turn's progress; at twice it,
  /// short stretches go unseen.
  static const double _paceStep = 1 / 128;

  /// The progress for a finger that has travelled [travel] logical pixels
  /// toward the hinge since the drag began, with the turn now at [current],
  /// where the search starts: it is quickest from the last move's progress,
  /// and finds the spot to within a tenth of a logical pixel.
  double progressFor(double travel, {double current = 0}) {
    final along = travel / pageLength;
    if (!(along > 0)) return 0;
    if (along >= _spotStart) {
      // Past the hinge, the rest of the turn starts at the rate the turn
      // reached the hinge at and speeds up to finish over the next page length
      // of travel; where that rate would finish it sooner, as for a spot
      // pressed near the hinge, it keeps that rate to the end.
      final rest = 1 - hingeProgress;
      final over = rest < _arrivalRate ? rest / _arrivalRate : 1.0;
      final past = over > 0 ? math.min(1.0, (along - _spotStart) / over) : 1.0;
      final gain = math.min(_arrivalRate, rest);
      return hingeProgress + gain * past + (rest - gain) * past * past;
    }
    for (final stretch in _paced) {
      if (along > stretch.first.along && along < stretch.last.along) {
        var i = 1;
        while (stretch[i].along < along) {
          i++;
        }
        final (a, b) = (stretch[i - 1], stretch[i]);
        return a.progress +
            (b.progress - a.progress) * (along - a.along) / (b.along - a.along);
      }
    }
    const spread = PageTurnConstants.dragLiftSpread;
    if (along <= spread) return along / spread * _spreadEnd;
    return _progressAt(_spotStart - along, from: current);
  }

  /// The progress and the lean angle for a finger that has moved [moved]
  /// logical pixels on screen from where it holds the page, on a page turning
  /// over [edge], with the turn now at [current].
  ///
  /// The lean angle is the pull's angle from straight toward the hinge, in
  /// degrees (`PageTurnAnimation.leanAngle`): 0 for no move or one straight
  /// toward it, positive toward the hinge's far end, and 90 along it. The
  /// progress is [progressFor] the length of the move, any part away from the
  /// hinge left out. Only a straight pull keeps the pressed spot under the
  /// finger.
  ({double progress, double leanAngle}) follow(
    Offset moved, {
    required PageTurnEdge edge,
    double current = 0,
  }) {
    final (:toward, :alongHinge) = edge.apart(moved);
    final pull = math.max(0.0, toward);
    return (
      progress: progressFor(
        math.sqrt(pull * pull + alongHinge * alongHinge),
        current: current,
      ),
      leanAngle: math.atan2(alongHinge, pull) * 180 / math.pi,
    );
  }

  /// The lean angle to draw a page with as it settles after the finger lets
  /// go: [leanAngle] when let go at progress [releasedAt], easing to 0 in step
  /// with the progress as the turn moves on to [settlesAt] (1 to turn on, 0 to
  /// fall back), so the page arrives straight; 0 all along where it was let go
  /// there.
  static double settlingLean({
    required double leanAngle,
    required double releasedAt,
    required double settlesAt,
    required double progress,
  }) {
    final span = releasedAt - settlesAt;
    if (span == 0) return 0;
    return leanAngle * ((progress - settlesAt) / span).clamp(0.0, 1.0);
  }

  /// Where the pressed spot is seen at progress [t], in page lengths from the
  /// hinge.
  double _spotAt(double t) => PageTurnPainter.paperAlong(
    progress: t,
    paperPosition: _spotStart,
    pageLength: pageLength,
    style: style,
    completionAngle: completionAngle,
    fingerStart: fingerStart,
  );

  /// The progress at which the pressed spot is seen at [x] page lengths from
  /// the hinge, to within a tenth of a logical pixel: between [lo], where it
  /// is seen at [loAlong] beyond [x], and [hi], where it is seen at [hiAlong]
  /// short of it. The search starts [from] a progress and steps by secants,
  /// halving the bracket where a step would leave it.
  double _progressAt(
    double x, {
    required double from,
    double lo = 0,
    double? loAlong,
    double? hi,
    double hiAlong = 0,
  }) {
    final close = 0.1 / pageLength;
    var low = lo, high = hi ?? hingeProgress;
    var t = from.clamp(low, high);
    var miss = _spotAt(t) - x;
    var lastT = miss > 0 ? high : low;
    var lastMiss = (miss > 0 ? hiAlong : loAlong ?? _spotStart) - x;
    for (var i = 0; i < _maxSteps && miss.abs() > close; i++) {
      if (miss > 0) {
        low = t;
      } else {
        high = t;
      }
      var next = t - miss * (t - lastT) / (miss - lastMiss);
      if (!(next > low && next < high)) next = (low + high) / 2;
      lastT = t;
      lastMiss = miss;
      t = next;
      miss = _spotAt(t) - x;
    }
    return t;
  }

  /// The progress at which the pressed spot is seen at the hinge, found
  /// between the last step of the search at which it is short of the hinge
  /// and the first at which it is not.
  double _findHinge() {
    var lo = 0.0, loAlong = _spotStart;
    var hi = _hingeSearchStep;
    while (true) {
      final hiAlong = _spotAt(hi);
      if (hiAlong <= 0) {
        return _progressAt(
          0,
          from: hi,
          lo: lo,
          loAlong: loAlong,
          hi: hi,
          hiAlong: hiAlong,
        );
      }
      if (hi >= 1) return 1;
      lo = hi;
      loAlong = hiAlong;
      hi = math.min(1.0, hi + _hingeSearchStep);
    }
  }

  /// Finds the stretches kept to [PageTurnConstants.dragMostPace]. The travel
  /// [progressFor] would otherwise take to each progress, sampled every
  /// [_paceStep], is held to grow by at least one over the pace per progress:
  /// raised going forward, lowered going back, and kept between the least
  /// travel from the start and the most that still reaches the hinge at the
  /// spot's start. The average of the two keeps the spot as near the finger
  /// as the pace allows. Each run of samples it moves, less ends it moves by
  /// no more than a tenth of a logical pixel, is a stretch, with the sample
  /// either side.
  List<List<_Travel>> _findPaced() {
    const spread = PageTurnConstants.dragLiftSpread;
    const least = 1 / PageTurnConstants.dragMostPace;
    final progress = [
      for (var p = 0.0; p < _spreadEnd; p += _paceStep) p,
      for (var p = _spreadEnd; p < hingeProgress; p += _paceStep) p,
      hingeProgress,
    ];
    var spot = _spotStart - spread;
    final travel = [
      for (final p in progress)
        if (p <= _spreadEnd)
          // On a page too short for the search to find the spread's end, it
          // ends at the start, which takes no travel.
          _spreadEnd == 0 ? 0.0 : p / _spreadEnd * spread
        else
          _spotStart - (spot = math.min(spot, _spotAt(p))),
    ]..last = _spotStart;
    final last = progress.length - 1;
    final raised = [...travel], lowered = [...travel];
    for (var i = 1; i <= last; i++) {
      final gain = (progress[i] - progress[i - 1]) * least;
      raised[i] = math.max(raised[i], raised[i - 1] + gain);
    }
    for (var i = last - 1; i >= 0; i--) {
      final gain = (progress[i + 1] - progress[i]) * least;
      lowered[i] = math.min(lowered[i], lowered[i + 1] - gain);
    }
    final even = [
      for (var i = 0; i <= last; i++)
        (math.max(lowered[i], progress[i] * least) +
                math.min(
                  raised[i],
                  _spotStart - (hingeProgress - progress[i]) * least,
                )) /
            2,
    ];
    final close = 0.1 / pageLength;
    bool moved(int i) => (even[i] - travel[i]).abs() > close;
    final stretches = <List<_Travel>>[];
    for (var i = 1; i < last; i++) {
      if (even[i] == travel[i]) continue;
      var start = i;
      while (even[i + 1] != travel[i + 1]) {
        i++;
      }
      var end = i;
      while (start <= end && !moved(start)) {
        start++;
      }
      while (end >= start && !moved(end)) {
        end--;
      }
      if (start <= end) {
        stretches.add([
          for (var j = start - 1; j <= end + 1; j++)
            (along: even[j], progress: progress[j]),
        ]);
      }
    }
    return stretches;
  }

  /// How much progress one page length of travel gives as the pressed spot
  /// reaches the hinge: one over how fast the spot moves there, from where it
  /// is seen a ten-thousandth of the progress before and after.
  ///
  /// 0 if the spot never reaches the hinge, so the rest of the turn takes no
  /// travel; infinite if it reaches it without moving toward it, so the turn
  /// finishes at once past it.
  double _rateAtHinge() {
    if (hingeProgress >= 1) return 0;
    const step = 1e-4;
    final before = math.max(0.0, hingeProgress - step);
    final after = math.min(1.0, hingeProgress + step);
    final speed = (_spotAt(before) - _spotAt(after)) / (after - before);
    return speed > 0 ? 1 / speed : double.infinity;
  }
}

/// A finger's travel along the page, in page lengths, and the progress for it.
typedef _Travel = ({double along, double progress});

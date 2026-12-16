import 'dart:math' as math;

import 'page_turn_constants.dart';
import 'page_turn_hinge.dart';

/// The finger modifier: how a turn started with the finger at [fingerStart]
/// changes the turn at progress [t] (0 to 1) with the completion [angle] θ in
/// radians. Its tuned numbers are in [PageTurnConstants], named below without
/// the class name.
///
/// [fingerStart] f is the finger's place as a share of the page's length from
/// the free edge, above 0, so the finger is at paper position s_f = 1 − f (s
/// from 0 at the hinge to 1 at the free edge). The turn's direction
/// θ·ρ(t) + shape(s, t) (the painter's `stripEnds`) becomes
///
/// ```
/// ψ(s) = θ·ρ(τ) + v·shape(s, τ) + arch(s)
/// ```
///
/// on the turn's own `clock` τ, with `curlShare` v of its shape and the
/// finger's `arch`. At f = 0, τ = t, v = 1 and there is no arch.
///
/// The finger first pushes the page into an arch while the free edge stays on
/// the desk (forming, on the clock g from 0 to 1), then the page lifts off
/// and turns (on the clock x from 0 to 1), at
///
/// ```
/// t_L = liftOffScale·f² / (f² + liftOffKnee)·(1 − f)^liftOffNearHinge
/// ```
///
/// within the first fifth of the turn. x is how far t is past it, eased in
/// over the handover, and forming runs on what is left:
///
/// ```
/// x = past(t − t_L, handover·t_L) / (1 − t_L)    g = (t − x·(1 − t_L)) / t_L
/// ```
///
/// So the push slows to a stop as the rotation picks up. past(u, e) is 0 up to
/// u = −e and u from u = e, rising with smootherstep's slope between.
///
/// While forming, the page is its height z(s) above the desk, and
/// ψ = asin(z'):
///
/// - From the hinge to the arch's top, archTopAt of the way to the finger:
///   z' ∝ (ε + wⁿ)(1 − w^K), w the share of the way to the top. With a the
///   arch's mean slope over archTallSlope, n = archPowerLow − archPowerDrop·a,
///   ε = archBulgeLow + archBulgeGrowth·a² and
///   K = archRoundingLow + archRoundingGrowth·a.
/// - From the top to the finger: from level to S, the tail's slope at the
///   finger, over the first farSideTurn of the way (z' = −S·q(2 − q)), then
///   straight at S.
/// - From the finger to the free edge (v = (s − s_f)/f): z = h·(1 − v/c)₊^m.
///   c moves from tailLiftedAtStart to the edge by g = tailReachAt (eased by
///   tailReachEase), with m = 2, then m eases to 1 by g = tailStraightBy.
///
/// The arch's top rises to archHeight·s_f·smootherstep(f/archFullFrom)·
/// g^archLateness, and the finger's height h lets the far side run straight
/// into the tail: top − h = (1 − farSideTurn/3)·S·(1 − archTopAt)·s_f with
/// S = h·m/(c·f). So the gripped spot only moves toward the hinge, and the
/// tail is straight before the free edge lifts.
///
/// After lift-off, with F the forming shape, h₀ = F(0) its direction at the
/// hinge and C = F − h₀, C⁺ = max(0, C), and q = hingeSooner:
///
/// ```
/// P = λ·(1 − (1 − x^swingEase)^(swingSpread·q^w)) + (1 − λ)·ρ(x)
/// θ·ρ(τ) = h₀ + (θ − h₀)·P
/// arch(s) = (1 − u)·(C − C⁺) + (1 − u_h)·C⁺
/// u = smootherstep(P / (archOpenBy·λ))
/// u_h = smootherstep(P / (hingeRiseSettledBy·λ))
/// v = smootherstep((P/λ − curlDelay·min(1, w/curlDelayFullFrom)²)
///                  / (curlRamp + curlRampPerShortfall·w))
/// λ = smootherstep(f / leadFrom)    w = (2π − θ) / π
/// ```
///
/// P is how far the page has rotated about the hinge since lift-off. The arch
/// opens (u), the rise by the hinge settles later (u_h), so no point turns
/// back, and the turn's own curl comes in (v), all as P goes. Near the free
/// edge (λ toward 0) the page is the turn itself. x, g and ρ(τ) are clamped
/// to 0 to 1, and a finger start under leastFingerStart is taken as that.
({double clock, double curlShare, double Function(double s) arch})
fingerModifier({
  required double t,
  required double fingerStart,
  required double angle,
}) {
  final f = math.max(fingerStart, PageTurnConstants.leastFingerStart);
  final shortOfFullTurn = (2 * math.pi - angle) / math.pi;
  final liftOff =
      PageTurnConstants.liftOffScale *
      f *
      f /
      (f * f + PageTurnConstants.liftOffKnee) *
      math.pow(1 - f, PageTurnConstants.liftOffNearHinge);
  final turning = _past(t - liftOff, PageTurnConstants.handover * liftOff);
  final x = math.min(1.0, turning / (1 - liftOff));
  final forming = _forming(((t - turning) / liftOff).clamp(0.0, 1.0), f);
  final hinge = forming(0);

  final lead = _smootherstep(f / PageTurnConstants.leadFrom);
  final rotated =
      lead *
          (1 -
              math.pow(
                1 - math.pow(x, PageTurnConstants.swingEase),
                PageTurnConstants.swingSpread *
                    math.pow(PageTurnConstants.hingeSooner, shortOfFullTurn),
              )) +
      (1 - lead) * hingeTurned(x, shortOfFullTurn);
  final hingeTurn = hinge + (angle - hinge) * rotated;
  // The turn's progress at which its hinge side has turned that far.
  final clock = progressAtHingeTurned(
    math.min(1.0, hingeTurn / angle),
    shortOfFullTurn,
  );
  final opened = _smootherstep(rotated / (PageTurnConstants.archOpenBy * lead));
  final settled = _smootherstep(
    rotated / (PageTurnConstants.hingeRiseSettledBy * lead),
  );
  final curlStart =
      PageTurnConstants.curlDelay *
      math.pow(
        math.min(1.0, shortOfFullTurn / PageTurnConstants.curlDelayFullFrom),
        2,
      );
  final curlShare = _smootherstep(
    (rotated / lead - curlStart) /
        (PageTurnConstants.curlRamp +
            PageTurnConstants.curlRampPerShortfall * shortOfFullTurn),
  );

  double arch(double s) {
    final shape = forming(s) - hinge;
    final above = math.max(0.0, shape);
    return (1 - opened) * (shape - above) + (1 - settled) * above;
  }

  return (clock: clock, curlShare: curlShare, arch: arch);
}

/// The page's direction ψ(s) while forming, at the forming clock [g] for the
/// finger start [f].
double Function(double s) _forming(double g, double f) {
  final fingerAt = 1 - f;
  final rising = PageTurnConstants.archTopAt * fingerAt;
  final falling = (1 - PageTurnConstants.archTopAt) * fingerAt;
  final reach = g / PageTurnConstants.tailReachAt;
  final top =
      PageTurnConstants.archHeight *
      fingerAt *
      _smootherstep(f / PageTurnConstants.archFullFrom) *
      math.pow(g, PageTurnConstants.archLateness);
  // Where the tail leaves the desk (its share of the tail from the finger),
  // and how it touches down: smoothly (2) until it is straight (1).
  final touchDown =
      PageTurnConstants.tailLiftedAtStart +
      (1 - PageTurnConstants.tailLiftedAtStart) *
          (reach - _past(reach - 1, PageTurnConstants.tailReachEase));
  final bend =
      2 -
      _smootherstep(
        (g - PageTurnConstants.tailReachAt) /
            (PageTurnConstants.tailStraightBy - PageTurnConstants.tailReachAt),
      );
  final finger =
      top /
      (1 +
          bend *
              falling *
              (1 - PageTurnConstants.farSideTurn / 3) /
              (touchDown * f));
  final tailSlope = finger * bend / (touchDown * f);

  final mean = top / rising;
  final tall = mean / PageTurnConstants.archTallSlope;
  final n =
      PageTurnConstants.archPowerLow - PageTurnConstants.archPowerDrop * tall;
  final e =
      PageTurnConstants.archBulgeLow +
      PageTurnConstants.archBulgeGrowth * tall * tall;
  final k =
      PageTurnConstants.archRoundingLow +
      PageTurnConstants.archRoundingGrowth * tall;
  final spread = e * k / (k + 1) + 1 / (n + 1) - 1 / (n + k + 1);

  double rise(double s) {
    final w = s / rising;
    return mean * (e + math.pow(w, n)) * (1 - math.pow(w, k)) / spread;
  }

  double fall(double s) {
    final q = math.min(
      1.0,
      (s - rising) / (PageTurnConstants.farSideTurn * falling),
    );
    return -tailSlope * q * (2 - q);
  }

  double tail(double s) =>
      -tailSlope *
      math.pow(math.max(0.0, 1 - (s - fingerAt) / (touchDown * f)), bend - 1);

  return (s) => math.asin(
    s < rising
        ? rise(s)
        : s < fingerAt
        ? fall(s)
        : tail(s),
  );
}

/// smootherstep(x): 0 up to x = 0, 1 from x = 1, and 6x⁵ − 15x⁴ + 10x³
/// between, at rest at both ends.
double _smootherstep(double x) {
  final c = x.clamp(0.0, 1.0);
  return c * c * c * (c * (6 * c - 15) + 10);
}

/// How far [u] is past 0, eased over u ∈ [−[ease], [ease]]: 0 up to −ease,
/// u from ease, and between them rising with smootherstep's slope (its
/// integral), so it starts and ends without a change of speed.
double _past(double u, double ease) {
  final r = (u + ease) / (2 * ease);
  final c = r.clamp(0.0, 1.0);
  return 2 *
      ease *
      (c * c * c * c * (c * (c - 3) + 2.5) + math.max(0.0, r - 1));
}

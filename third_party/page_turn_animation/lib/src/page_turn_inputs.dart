/// The contract of the page turn's inputs: the completion angle, the finger
/// start, the finger across and the lean angle, each with its standard value
/// and the range it is accepted in, and the check that rejects a value
/// outside its range.
///
/// The standard page turn is the page turned from its free edge onto the back
/// of the stack, straight toward the hinge: [standardCompletionAngle] with
/// [standardFingerStart] and [standardLeanAngle], at which the turn is the
/// same at any finger across. These are the defaults of [PageTurnAnimation],
/// which checks its inputs with [validate].
abstract final class PageTurnInputs {
  /// The completion angle of the standard turn, in degrees: the page lies
  /// down on the back of the stack. It is the greatest completion angle,
  /// [maxCompletionAngle].
  static const double standardCompletionAngle = 360.0;

  /// The least completion angle, in degrees: flat on the desk beside the
  /// stack.
  static const double minCompletionAngle = 180.0;

  /// The greatest completion angle, in degrees: the standard turn's,
  /// [standardCompletionAngle].
  static const double maxCompletionAngle = standardCompletionAngle;

  /// The finger start of the standard turn: the page is turned from its free
  /// edge. It is the least finger start, [minFingerStart].
  static const double standardFingerStart = 0.0;

  /// The least finger start: the standard turn's, [standardFingerStart].
  static const double minFingerStart = standardFingerStart;

  /// The greatest finger start: a tenth of the page's length short of the
  /// hinge.
  static const double maxFingerStart = 0.9;

  /// The standard finger across: the middle of the hinge's length.
  static const double standardFingerAcross = 0.5;

  /// The least finger across: the hinge's start.
  static const double minFingerAcross = 0.0;

  /// The greatest finger across: the hinge's far end.
  static const double maxFingerAcross = 1.0;

  /// The lean angle of the standard turn, in degrees: straight toward the
  /// hinge.
  static const double standardLeanAngle = 0.0;

  /// The least lean angle, in degrees: along the hinge toward its start.
  static const double minLeanAngle = -90.0;

  /// The greatest lean angle, in degrees: along the hinge toward its far end.
  static const double maxLeanAngle = 90.0;

  /// Whether [completionAngle] is accepted: from [minCompletionAngle] to
  /// [maxCompletionAngle] inclusive, and so finite.
  static bool isValidCompletionAngle(double completionAngle) =>
      completionAngle >= minCompletionAngle &&
      completionAngle <= maxCompletionAngle;

  /// Whether [fingerStart] is accepted: from [minFingerStart] to
  /// [maxFingerStart] inclusive, and so finite.
  static bool isValidFingerStart(double fingerStart) =>
      fingerStart >= minFingerStart && fingerStart <= maxFingerStart;

  /// Whether [fingerAcross] is accepted: from [minFingerAcross] to
  /// [maxFingerAcross] inclusive, and so finite.
  static bool isValidFingerAcross(double fingerAcross) =>
      fingerAcross >= minFingerAcross && fingerAcross <= maxFingerAcross;

  /// Whether [leanAngle] is accepted: from [minLeanAngle] to [maxLeanAngle]
  /// inclusive, and so finite.
  static bool isValidLeanAngle(double leanAngle) =>
      leanAngle >= minLeanAngle && leanAngle <= maxLeanAngle;

  /// Throws an [ArgumentError] naming the first input that is not accepted,
  /// checked in this order: `completionAngle` ([isValidCompletionAngle]),
  /// `fingerStart` ([isValidFingerStart]), `fingerAcross`
  /// ([isValidFingerAcross]) and `leanAngle` ([isValidLeanAngle]).
  ///
  /// Each input defaults to the standard turn's, so a caller passes the inputs
  /// it has.
  static void validate({
    double completionAngle = standardCompletionAngle,
    double fingerStart = standardFingerStart,
    double fingerAcross = standardFingerAcross,
    double leanAngle = standardLeanAngle,
  }) {
    if (!isValidCompletionAngle(completionAngle)) {
      throw ArgumentError.value(
        completionAngle,
        'completionAngle',
        'Must be finite and between $minCompletionAngle and '
            '$maxCompletionAngle degrees inclusive.',
      );
    }
    if (!isValidFingerStart(fingerStart)) {
      throw ArgumentError.value(
        fingerStart,
        'fingerStart',
        'Must be finite and between $minFingerStart and $maxFingerStart '
            'inclusive.',
      );
    }
    if (!isValidFingerAcross(fingerAcross)) {
      throw ArgumentError.value(
        fingerAcross,
        'fingerAcross',
        'Must be finite and between $minFingerAcross and $maxFingerAcross '
            'inclusive.',
      );
    }
    if (!isValidLeanAngle(leanAngle)) {
      throw ArgumentError.value(
        leanAngle,
        'leanAngle',
        'Must be finite and between $minLeanAngle and $maxLeanAngle '
            'degrees inclusive.',
      );
    }
  }
}

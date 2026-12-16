part of '../page_turn_painter.dart';

/// The heights above a surface the page's shadow is blurred at, by a
/// style's [PageTurnStyle.shadowBlurRadius], and the paints the shadow is
/// drawn with: at each height ([papers]) and, for each surface, its layer
/// ([layer]). They depend on a style's blur radius and shadow colour alone,
/// so they are made for those ([PageTurnShadowBlurs.of]) and kept for the
/// frames [PageTurnPainter] paints in a style with them.
///
/// Paper casts its shadow blurred by the radius's sigma times its height
/// above the surface in page lengths: sharp where it meets the surface, and
/// as soft as a [BoxShadow] of the radius a page length up. The shadow is
/// blurred at a page length up and at each height
/// [PageTurnConstants.shadowBlurStep] times lower than the one above it, down
/// to the lowest blurred by at least [PageTurnConstants.leastShadowBlur], and
/// drawn sharp at the surface. Paper between two of these heights casts its
/// shadow at both, the more at the nearer, and paper above the highest at
/// the highest. A radius whose sigma is under the least blur, as 0 is,
/// gives the surface as the only height: all paper is at or above it, the
/// shadow is sharp, and none of it is blurred, cut at a height or shared.
/// As the radius grows past one at which a height is added, the shadow
/// changes a little at once rather than gradually.
///
/// Where there is more than one height, a bit of paper's shadow is shared
/// between the draws at two of them, so the draws add up (`BlendMode.plus`)
/// to its whole coverage, and the layer gives their coverage the shadow's
/// colour however much it adds up to. With the surface alone nothing is
/// shared, and paper over paper covers the layer as light through sheets of
/// it is dimmed (`BlendMode.srcOver`): opaque paper once, and see-through
/// paper over see-through paper darker, but not as dark as opaque paper.
/// These are two ways of composing the draws, chosen here by whether there
/// is a height above the surface: adding is what lets shares add up, and it
/// counts see-through paper over itself in full.
///
/// On native platforms, making the papers makes the blurs' objects in the
/// engine, so the first frame drawn with them does not; on the web, the
/// engine makes them at the first frame drawn with them. The layer's paint,
/// and with it its colour filter, is made at the first frame drawn with it,
/// so a shadow colour that cannot be drawn fails where it is drawn, not
/// where the set is made.
final class PageTurnShadowBlurs {
  /// The heights and paints of the shadow in [style]: the [heights] and
  /// [papers] made now, and the [layer] at its first use.
  factory PageTurnShadowBlurs(PageTurnStyle style) {
    // The heights below end only with a step over 1 and a least blur over 0.
    assert(
      PageTurnConstants.shadowBlurStep > 1 &&
          PageTurnConstants.leastShadowBlur > 0,
    );
    final sigma = Shadow.convertRadiusToSigma(style.shadowBlurRadius);
    // From a page length down, each height the step lower than the last,
    // while it is blurred by at least the least blur.
    final blurred = [
      for (
        var h = 1.0;
        h * sigma >= PageTurnConstants.leastShadowBlur;
        h /= PageTurnConstants.shadowBlurStep
      )
        h,
    ].reversed;
    final heights = Float64List.fromList([0, ...blurred]);
    final blend = heights.length > 1 ? BlendMode.plus : BlendMode.srcOver;
    return PageTurnShadowBlurs._(
      style.shadowBlurRadius,
      style.shadowColor,
      heights,
      [
        Paint()..blendMode = blend,
        for (final h in blurred)
          Paint()
            ..blendMode = blend
            ..imageFilter = ui.ImageFilter.blur(
              sigmaX: h * sigma,
              sigmaY: h * sigma,
            ),
      ],
    );
  }

  PageTurnShadowBlurs._(
    this.blurRadius,
    this.shadowColor,
    this.heights,
    this.papers,
  );

  /// The heights and paints of the shadow in [style]: those this last made,
  /// where they are for its blur radius and shadow colour, and otherwise
  /// made now and kept for the next. So painting in one style makes them
  /// once, however often whatever paints is built or a turn starts. Only the
  /// last made are kept, so painting by turns in styles of different blur
  /// radii or shadow colours makes them again at each change.
  factory PageTurnShadowBlurs.of(PageTurnStyle style) {
    final last = _last;
    if (last != null && last.isFor(style)) return last;
    return _last = PageTurnShadowBlurs(style);
  }

  /// What [PageTurnShadowBlurs.of] last made.
  static PageTurnShadowBlurs? _last;

  /// The [PageTurnStyle.shadowBlurRadius] these are made for.
  final double blurRadius;

  /// The [PageTurnStyle.shadowColor] these are made for.
  final Color shadowColor;

  /// The heights, in page lengths above the surface, from the surface (0) up
  /// to at most a page length.
  final Float64List heights;

  /// The paint a side's image is drawn with as the shadow at each of the
  /// [heights]: with the height's blur (none at the surface), and composed
  /// with the other draws as there is one height or more. A frame gives it
  /// the image ([Paint.shader]) for each draw, and takes it back after.
  final List<Paint> papers;

  /// The paint each surface's layer of the shadow is drawn with: with the
  /// shadow's colour where it is drawn at more than one height. Made at its
  /// first use, by the first frame that draws the shadow. A frame gives it the
  /// shadow's opacity ([Paint.color]).
  late final Paint layer = Paint()
    ..colorFilter = heights.length > 1
        ? ColorFilter.mode(shadowColor.withValues(alpha: 1), BlendMode.srcIn)
        : null;

  /// Whether these are the heights and paints of the shadow in [style]:
  /// whether they are made for its blur radius and shadow colour.
  bool isFor(PageTurnStyle style) =>
      style.shadowBlurRadius == blurRadius && style.shadowColor == shadowColor;
}

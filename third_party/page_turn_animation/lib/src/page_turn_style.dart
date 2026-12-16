import 'package:flutter/widgets.dart';

/// How a turning page is drawn: the colour of its back, its shadow and
/// shading as from a lamp over the hinge, how tightly it curls and how finely
/// it is drawn.
///
/// Example:
/// ```dart
/// PageTurnAnimation(
///   image: capturedImage,
///   animation: animationController,
///   direction: PageTurnDirection.forward,
///   style: PageTurnStyle(
///     backgroundColor: Colors.grey[100]!,
///     shadowColor: Colors.black,
///     shadowOpacity: 0.8,
///   ),
/// )
/// ```
@immutable
class PageTurnStyle {
  /// Creates a style; each setting left out takes its default.
  ///
  /// A style is checked where it draws a turn ([PageTurnAnimation],
  /// [PageTurnView] and [PageTurnDragProgress]), which throw an
  /// [ArgumentError] naming a setting outside its range.
  const PageTurnStyle({
    this.backgroundColor = const Color(0xFFFFFFFF),
    this.shadowColor = const Color(0xFF000000),
    this.shadowOpacity = 0.9,
    this.shadowBlurRadius = 20.0,
    this.shadowBeyondPage = false,
    this.lampDistanceFromPage = 2.0,
    this.segments = 100,
    this.curlIntensity = 1.0,
  });

  /// The color of the turning page's back, seen wherever the back faces the
  /// viewer, when there is no back image (`PageTurnAnimation.backImage`). The
  /// back has the front image's outline: it is see-through where that image
  /// is. Its opacity also determines how much of the light that side stops.
  ///
  /// Defaults to opaque white, `Color(0xFFFFFFFF)`.
  final Color backgroundColor;

  /// The color of the page's shadow and shading. Its alpha is not used: how
  /// dark they are is [shadowOpacity].
  ///
  /// Defaults to black, `Color(0xFF000000)`.
  final Color shadowColor;

  /// How dark the page's shadow and shading are, from 0.0 (none) to 1.0
  /// (the darkest) inclusive. The page's shadow on the surfaces under it is
  /// [shadowColor] at 60% of this opacity where opaque paper casts it, and
  /// lighter where the side of the page facing the lamp is partly
  /// see-through; its shading is never darker than [shadowColor] at 60% of
  /// it. At 0 the shadows are not worked out in any frame.
  ///
  /// Defaults to 0.9.
  final double shadowOpacity;

  /// How soft the page's shadow on the surfaces under it is, in logical pixels:
  /// paper a page length (the page's length from the hinge to its free edge)
  /// above the surface casts its shadow blurred as a [BoxShadow] with this blur
  /// radius is, and lower paper's shadow less, in proportion to its height:
  /// sharp where the paper meets the surface and softer the higher the paper
  /// is. The shadow is blurred at a page length up and at heights each half the
  /// one above, down to the lowest blurred by at least 1 logical pixel (as a
  /// sigma); paper between two of them casts its shadow at both, the more at
  /// the nearer, and paper below the lowest casts it both there and sharp. The
  /// shadow softens as the radius grows, and a larger radius adds lower
  /// heights, at each of which it changes a little at once. A radius under
  /// about 0.866, too small to blur even paper a page length up by 1 pixel,
  /// draws it sharp, as 0 does. Must be finite and at least 0.
  ///
  /// Defaults to 20.0.
  final double shadowBlurRadius;

  /// Whether the page's shadow may fall outside the page's own area and the
  /// area the page lands on beyond the hinge: up to a page length past the
  /// sides of both and, on the content beneath the page, past the page's far
  /// end. There it is drawn over what was painted before the page's widget and
  /// under what is painted after it, and a clip around the widget cuts it. If
  /// false, the shadow stays within those two areas.
  ///
  /// Defaults to false.
  final bool shadowBeyondPage;

  /// How far the lamp is above the hinge, in page lengths (the page's length
  /// from the hinge to its free edge). It must be more than 1, above the
  /// highest the page reaches, and finite. A nearer lamp throws the page's
  /// shadow further out.
  ///
  /// Defaults to 2.0.
  final double lampDistanceFromPage;

  /// How many strips the page's curl is drawn in, along its length: more
  /// draw a smoother curl, fewer draw faster but can look jagged. A page is
  /// cut into no more than one strip per logical pixel of its length, and
  /// into at least one. Must be greater than 0.
  ///
  /// Defaults to 100.
  final int segments;

  /// How tightly the page rolls as it turns.
  ///
  /// Values greater than 1.0 roll the page more tightly, carrying its free
  /// edge closer past the hinge; values less than 1.0 roll it more gently,
  /// toward a page that turns over almost flat. Must be finite and greater
  /// than 0.
  ///
  /// Defaults to 1.0.
  final double curlIntensity;

  /// Creates a copy of this style with the given fields replaced.
  ///
  /// Example:
  /// ```dart
  /// final customStyle = PageTurnStyle.defaults.copyWith(
  ///   shadowOpacity: 0.5,
  ///   segments: 50,
  /// );
  /// ```
  PageTurnStyle copyWith({
    Color? backgroundColor,
    Color? shadowColor,
    double? shadowOpacity,
    double? shadowBlurRadius,
    bool? shadowBeyondPage,
    double? lampDistanceFromPage,
    int? segments,
    double? curlIntensity,
  }) {
    return PageTurnStyle(
      backgroundColor: backgroundColor ?? this.backgroundColor,
      shadowColor: shadowColor ?? this.shadowColor,
      shadowOpacity: shadowOpacity ?? this.shadowOpacity,
      shadowBlurRadius: shadowBlurRadius ?? this.shadowBlurRadius,
      shadowBeyondPage: shadowBeyondPage ?? this.shadowBeyondPage,
      lampDistanceFromPage: lampDistanceFromPage ?? this.lampDistanceFromPage,
      segments: segments ?? this.segments,
      curlIntensity: curlIntensity ?? this.curlIntensity,
    );
  }

  /// The style with every setting at its default.
  static const PageTurnStyle defaults = PageTurnStyle();

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PageTurnStyle &&
        other.backgroundColor == backgroundColor &&
        other.shadowColor == shadowColor &&
        other.shadowOpacity == shadowOpacity &&
        other.shadowBlurRadius == shadowBlurRadius &&
        other.shadowBeyondPage == shadowBeyondPage &&
        other.lampDistanceFromPage == lampDistanceFromPage &&
        other.segments == segments &&
        other.curlIntensity == curlIntensity;
  }

  @override
  int get hashCode {
    return Object.hash(
      backgroundColor,
      shadowColor,
      shadowOpacity,
      shadowBlurRadius,
      shadowBeyondPage,
      lampDistanceFromPage,
      segments,
      curlIntensity,
    );
  }

  @override
  String toString() {
    return 'PageTurnStyle('
        'backgroundColor: $backgroundColor, '
        'shadowColor: $shadowColor, '
        'shadowOpacity: $shadowOpacity, '
        'shadowBlurRadius: $shadowBlurRadius, '
        'shadowBeyondPage: $shadowBeyondPage, '
        'lampDistanceFromPage: $lampDistanceFromPage, '
        'segments: $segments, '
        'curlIntensity: $curlIntensity)';
  }
}

/// The check made of a style where it draws a turn.
extension PageTurnStyleRules on PageTurnStyle {
  /// Throws an [ArgumentError] naming the first setting that breaks its rule,
  /// checked in this order: `shadowOpacity`, `shadowBlurRadius`,
  /// `lampDistanceFromPage`, `segments`, `curlIntensity`.
  void validate() {
    if (!(shadowOpacity >= 0 && shadowOpacity <= 1)) {
      throw ArgumentError.value(
        shadowOpacity,
        'shadowOpacity',
        'Must be from 0 to 1 inclusive.',
      );
    }
    if (!(shadowBlurRadius >= 0 && shadowBlurRadius.isFinite)) {
      throw ArgumentError.value(
        shadowBlurRadius,
        'shadowBlurRadius',
        'Must be finite and at least 0.',
      );
    }
    if (!(lampDistanceFromPage > 1 && lampDistanceFromPage.isFinite)) {
      throw ArgumentError.value(
        lampDistanceFromPage,
        'lampDistanceFromPage',
        'Must be finite and greater than 1.',
      );
    }
    if (segments <= 0) {
      throw ArgumentError.value(
        segments,
        'segments',
        'Must be greater than 0.',
      );
    }
    if (!(curlIntensity > 0 && curlIntensity.isFinite)) {
      throw ArgumentError.value(
        curlIntensity,
        'curlIntensity',
        'Must be finite and greater than 0.',
      );
    }
  }
}

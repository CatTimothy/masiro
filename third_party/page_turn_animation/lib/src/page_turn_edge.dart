import 'dart:ui' show Offset;

/// The edge a page turns over: its hinge, where a book or a pad is bound.
///
/// With [PageTurnDirection], it sets how the page moves:
///
/// | Edge | Direction | How the page moves |
/// |------|-----------|--------------------|
/// | [top] | forward | Curls up and away over the top edge |
/// | [top] | backward | Curls down into view from the top edge |
/// | [bottom] | forward | Curls down and away over the bottom edge |
/// | [bottom] | backward | Curls up into view from the bottom edge |
/// | [left] | forward | Curls left and away over the left edge |
/// | [left] | backward | Curls right into view from the left edge |
/// | [right] | forward | Curls right and away over the right edge |
/// | [right] | backward | Curls left into view from the right edge |
///
/// ```dart
/// // A book read left to right: its right-hand page turns over its left
/// // edge, the spine.
/// PageTurnAnimation(
///   image: pageImage,
///   animation: controller,
///   direction: PageTurnDirection.forward,
///   edge: PageTurnEdge.left,
/// )
/// ```
enum PageTurnEdge {
  /// The top edge, as of a notepad or a wall calendar. [PageTurnAnimation]
  /// turns its page over it unless given another edge.
  top,

  /// The bottom edge, as of a pad bound at the bottom.
  bottom,

  /// The left edge, as of a book read left to right: its right-hand page
  /// turns over its left edge, the spine.
  left,

  /// The right edge, as of a book read right to left, such as manga.
  right,
}

/// How a [PageTurnEdge] lays the page's length and its hinge on screen: what
/// an app measures its own drag on a [PageTurnAnimation] with
/// ([PageTurnDragProgress]).
///
/// ```dart
/// // How far a touch at `position` on a page of `size` is from the hinge.
/// final length = edge.isVerticalAxis ? size.height : size.width;
/// final onAxis = edge.isVerticalAxis ? position.dy : position.dx;
/// final fromHinge = edge.requiresCoordinateFlip ? length - onAxis : onAxis;
/// ```
extension PageTurnEdgeExtension on PageTurnEdge {
  /// Whether the page's length runs down the screen: true for [top] and
  /// [bottom], whose hinges run across it.
  bool get isVerticalAxis =>
      this == PageTurnEdge.top || this == PageTurnEdge.bottom;

  /// Whether the hinge is on the far side of the screen, so that distances
  /// from it are measured back from the screen's bottom or right: true for
  /// [bottom] and [right].
  bool get requiresCoordinateFlip =>
      this == PageTurnEdge.bottom || this == PageTurnEdge.right;

  /// [moved], a move on screen, taken apart for a page that turns over this
  /// edge: how far it goes toward the hinge, and how far along the hinge
  /// toward its far end (down the screen for [left] and [right], to the right
  /// for [top] and [bottom]).
  ({double toward, double alongHinge}) apart(Offset moved) {
    final (alongPage, alongHinge) = isVerticalAxis
        ? (moved.dy, moved.dx)
        : (moved.dx, moved.dy);
    return (
      toward: requiresCoordinateFlip ? alongPage : -alongPage,
      alongHinge: alongHinge,
    );
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Alignment, Offset, Rect, Size;

import '../page_turn_direction.dart';
import '../page_turn_edge.dart';
import '../page_turn_inputs.dart';

/// How a [PageTurnView] lays out its sheets of paper, each of which has a
/// front and a back.
@immutable
sealed class PageTurnLayout {
  /// One sheet at a time, filling the view: a single stack. A sheet turns
  /// over the view's edge, showing its back as it turns, and goes behind the
  /// stack, out of sight.
  const factory PageTurnLayout.single() = _Single;

  /// An open book: two single stacks joined at the spine, which runs through
  /// the middle of the view and is the edge the sheets turn over
  /// ([PageTurnView.edge]). A sheet turns over the spine and lands back up on
  /// the facing side, so the side facing a sheet's front is the back of the
  /// sheet turned before it.
  ///
  /// Pages ([PageTurnView.builder], or a list of them) are laid onto the
  /// sheets from the back of the first, so that the first page, on its back,
  /// faces the second, on the next sheet's front. With [cover], which is off
  /// unless it is set, they start on the first sheet's front: the first page
  /// stands alone as the cover, and the second and third face each other.
  /// With sheets ([PageTurnView.sheets]), the first sheet's front always
  /// stands alone and [cover] does not apply. Where a side has nothing facing
  /// it, the view draws nothing there and a touch reaches what lies behind the
  /// view.
  ///
  /// [backTurn] is how a turn back that runs on its own is drawn: by
  /// default, as the forward turn played backward.
  const factory PageTurnLayout.book({bool cover, PageTurnBackTurn backTurn}) =
      _Book;
}

/// How the book layout ([PageTurnLayout.book]) draws a turn back that runs on
/// its own: one from [PageTurnController.previousPage], from
/// [PageTurnController.animateToPage] to an earlier page, or from a screen
/// reader's scroll action.
///
/// The reader's drag back always lifts the facing side ([turnedOver]), so
/// that it can hold the paper under the finger.
enum PageTurnBackTurn {
  /// The forward turn between the same pages, played backward: the sheet
  /// comes back over the spine the way it went.
  reversed,

  /// The facing side lifts from its free edge and turns back over the spine.
  turnedOver,
}

final class _Single implements PageTurnLayout {
  const _Single();

  @override
  bool operator ==(Object other) => other is _Single;

  @override
  int get hashCode => (_Single).hashCode;

  @override
  String toString() => 'PageTurnLayout.single()';
}

final class _Book implements PageTurnLayout {
  const _Book({this.cover = false, this.backTurn = PageTurnBackTurn.reversed});

  final bool cover;
  final PageTurnBackTurn backTurn;

  @override
  bool operator ==(Object other) =>
      other is _Book && other.cover == cover && other.backTurn == backTurn;

  @override
  int get hashCode => Object.hash(_Book, cover, backTurn);

  @override
  String toString() =>
      'PageTurnLayout.book(cover: $cover, backTurn: ${backTurn.name})';
}

/// Where a side lies in a view: the share of the view's width and height it
/// takes, and its alignment in the view.
typedef PageTurnSideBox = ({
  Alignment alignment,
  double widthFactor,
  double heightFactor,
});

/// A [PageTurnSideBox] in a view of a size.
extension PageTurnSideBoxInView on PageTurnSideBox {
  /// The box in a view of [size] whose top left is the origin.
  Rect inView(Size size) => alignment.inscribe(
    Size(size.width * widthFactor, size.height * heightFactor),
    Offset.zero & size,
  );
}

/// What a turn turns, its sheets together as one: the side on its [face]
/// pictured on the turning paper's front and the side on its [back] on its
/// back, turned over [edge] in [direction] onto the surface at
/// [completionAngle].
typedef PageTurnSheet = ({
  int face,
  int back,
  PageTurnEdge edge,
  PageTurnDirection direction,
  double completionAngle,
});

/// The other side of the sheet that [side] is on, as
/// [PageTurnLayoutSheets] numbers the sides.
int otherSideOf(int side) => side ^ 1;

/// The geometry of a view's sheets in a [PageTurnLayout].
///
/// A position is the number of sheets turned. A side is numbered by its
/// sheet: the front of sheet k is side 2k, and its back is side 2k + 1, so
/// the sides of a book run in reading order.
extension PageTurnLayoutSheets on PageTurnLayout {
  bool get isBook => this is _Book;

  /// Whether this is a book whose first page stands alone
  /// ([PageTurnLayout.book]'s cover).
  bool get hasCover => switch (this) {
    _Book(:final cover) => cover,
    _Single() => false,
  };

  /// The last position of a view of [sheetCount] sheets: the one showing the
  /// last sheet in the single layout, and the one with every sheet turned in
  /// the book.
  int lastPosition(int sheetCount) => isBook ? sheetCount : sheetCount - 1;

  /// The sides shown at [position], in reading order: the front of its sheet,
  /// and in the book the back of the sheet before it first.
  List<int> sidesAt(int position) =>
      isBook ? [2 * position - 1, 2 * position] : [2 * position];

  /// The position at which [side] is shown, or, for the back of a sheet in
  /// the single layout, from which its sheet turns.
  int positionShowing(int side) => isBook ? (side + 1) ~/ 2 : side ~/ 2;

  /// The sides a turn between the positions [a] and [b] turns: the front of
  /// the first sheet it turns and the back of the last.
  (int front, int back) sidesTurned(int a, int b) =>
      a < b ? (2 * a, 2 * b - 1) : (2 * b, 2 * a - 1);

  /// The sides a turn between the positions [a] and [b] shows: those at
  /// each, and those it turns ([sidesTurned]).
  Set<int> sidesOfTurn(int a, int b) {
    final (front, back) = sidesTurned(a, b);
    return {...sidesAt(a), ...sidesAt(b), front, back};
  }

  /// Where [side] lies in a view whose sheets turn over [edge]: all of the
  /// view in the single layout; in the book, a front on the half away from
  /// [edge] and a back on the half toward it.
  PageTurnSideBox boxOf(int side, PageTurnEdge edge) {
    if (!isBook) {
      return (alignment: Alignment.center, widthFactor: 1, heightFactor: 1);
    }
    final towardEdge = switch (edge) {
      PageTurnEdge.left => Alignment.centerLeft,
      PageTurnEdge.right => Alignment.centerRight,
      PageTurnEdge.top => Alignment.topCenter,
      PageTurnEdge.bottom => Alignment.bottomCenter,
    };
    return (
      alignment: side.isEven ? -towardEdge : towardEdge,
      widthFactor: edge.isVerticalAxis ? 1 : 0.5,
      heightFactor: edge.isVerticalAxis ? 0.5 : 1,
    );
  }

  /// What the turn from the position [from] to the position [to] turns, by
  /// the reader's drag if [dragged] and otherwise on its own, over [edge].
  ///
  /// A turn forward turns its sheets over [edge], front up; a turn back is
  /// the same turn played backward. In the book, a turn back by a drag or
  /// with [PageTurnBackTurn.turnedOver] instead lifts the facing side: the
  /// sheets turn forward over their other edge, back up.
  PageTurnSheet sheetFor({
    required int from,
    required int to,
    required PageTurnEdge edge,
    required bool dragged,
  }) {
    final forward = to > from;
    final (front, back) = sidesTurned(from, to);
    final liftsFacingSide = switch (this) {
      _Book(:final backTurn) =>
        !forward && (dragged || backTurn == PageTurnBackTurn.turnedOver),
      _Single() => false,
    };
    if (liftsFacingSide) {
      return (
        face: back,
        back: front,
        edge: switch (edge) {
          PageTurnEdge.left => PageTurnEdge.right,
          PageTurnEdge.right => PageTurnEdge.left,
          PageTurnEdge.top => PageTurnEdge.bottom,
          PageTurnEdge.bottom => PageTurnEdge.top,
        },
        direction: PageTurnDirection.forward,
        completionAngle: PageTurnInputs.minCompletionAngle,
      );
    }
    return (
      face: front,
      back: back,
      edge: edge,
      direction: forward
          ? PageTurnDirection.forward
          : PageTurnDirection.backward,
      completionAngle: isBook
          ? PageTurnInputs.minCompletionAngle
          : PageTurnInputs.standardCompletionAngle,
    );
  }
}

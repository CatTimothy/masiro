import 'package:flutter/widgets.dart';

import 'page_turn_layout.dart';

/// What a [PageTurnView] shows, as the sides of its sheets
/// ([PageTurnLayoutSheets]): pages it lays onto sheets ([PageTurnPages]), or
/// sheets the app builds side by side ([PageTurnSheets]).
///
/// Each counts pages as the app does: the controller, the callbacks,
/// `maxTurnTo` and screen readers count pages for pages, and positions for
/// sheets.
sealed class PageTurnContent {
  const PageTurnContent();

  /// Throws a [RangeError] if the app's count is negative.
  void validate();

  /// The first and last positions the view can show in [layout]: those of
  /// its first and last pages. Null where it has nothing to show.
  ({int first, int last})? positions(PageTurnLayout layout) {
    final count = pageCount(layout);
    return count == 0
        ? null
        : (first: positionOf(0, layout), last: positionOf(count - 1, layout));
  }

  /// The number of pages, as the app counts them.
  int pageCount(PageTurnLayout layout);

  /// The page the app counts at [position], one of [positions].
  int pageAt(int position, PageTurnLayout layout);

  /// The position at which [page], one of [pageCount], is shown.
  int positionOf(int page, PageTurnLayout layout);

  /// What the app counts, for messages: 'page' or 'position'.
  String get pageNoun;

  /// Whether [side] is part of what the view shows. A side that is not is
  /// never built.
  bool has(int side, PageTurnLayout layout);

  /// Builds [side], one the view [has]: null for plain paper.
  Widget? build(BuildContext context, int side, PageTurnLayout layout);

  /// What [side] keeps its state by, from one build and layout to the next:
  /// a page by its page, a sheet's side by the side, never the one for the
  /// other.
  Object keyOf(int side, PageTurnLayout layout);

  /// The index of [side] among the items a screen reader is told of.
  int itemOf(int side, PageTurnLayout layout);

  /// The number of items a screen reader is told of.
  int itemCount(PageTurnLayout layout);

  /// [side] as a message names it, such as 'page 3'.
  String describe(int side, PageTurnLayout layout);
}

/// [count] pages, built by [builder], laid onto sheets: in the single layout
/// one to a sheet, on its front; in the book two to a sheet, front then
/// back, from the back of the first sheet, or from its front with a cover.
final class PageTurnPages extends PageTurnContent {
  const PageTurnPages(this.count, this.builder);

  final int count;
  final IndexedWidgetBuilder builder;

  /// The side [page] lies on.
  int _sideOf(int page, PageTurnLayout layout) => !layout.isBook
      ? 2 * page
      : layout.hasCover
      ? page
      : page + 1;

  /// The page on [side], or null where none is.
  int? _pageOn(int side, PageTurnLayout layout) {
    final page = !layout.isBook
        ? (side.isEven ? side ~/ 2 : -1)
        : layout.hasCover
        ? side
        : side - 1;
    return page >= 0 && page < count ? page : null;
  }

  @override
  void validate() => RangeError.checkNotNegative(count, 'itemCount');

  @override
  int pageCount(PageTurnLayout layout) => count;

  /// The lowest page shown there.
  @override
  int pageAt(int position, PageTurnLayout layout) => layout
      .sidesAt(position)
      .map((side) => _pageOn(side, layout))
      .nonNulls
      .first;

  @override
  int positionOf(int page, PageTurnLayout layout) =>
      layout.positionShowing(_sideOf(page, layout));

  @override
  String get pageNoun => 'page';

  @override
  bool has(int side, PageTurnLayout layout) => _pageOn(side, layout) != null;

  @override
  Widget build(BuildContext context, int side, PageTurnLayout layout) =>
      builder(context, _pageOn(side, layout)!);

  @override
  Object keyOf(int side, PageTurnLayout layout) =>
      (page: _pageOn(side, layout)!);

  @override
  int itemOf(int side, PageTurnLayout layout) => _pageOn(side, layout)!;

  @override
  int itemCount(PageTurnLayout layout) => count;

  @override
  String describe(int side, PageTurnLayout layout) =>
      'page ${_pageOn(side, layout)}';
}

/// [count] sheets, whose fronts [front] builds and backs [back] builds; every
/// back is plain paper where [back] is null.
final class PageTurnSheets extends PageTurnContent {
  const PageTurnSheets(this.count, this.front, this.back);

  final int count;
  final NullableIndexedWidgetBuilder front;
  final NullableIndexedWidgetBuilder? back;

  @override
  void validate() => RangeError.checkNotNegative(count, 'sheetCount');

  @override
  int pageCount(PageTurnLayout layout) =>
      count == 0 ? 0 : layout.lastPosition(count) + 1;

  @override
  int pageAt(int position, PageTurnLayout layout) => position;

  @override
  int positionOf(int page, PageTurnLayout layout) => page;

  @override
  String get pageNoun => 'position';

  /// In the single layout a plain back is never built: the turning sheet
  /// draws it in the style's colour. So without [back] no back is one of its
  /// sides.
  @override
  bool has(int side, PageTurnLayout layout) =>
      side >= 0 &&
      side < 2 * count &&
      (side.isEven || back != null || layout.isBook);

  @override
  Widget? build(BuildContext context, int side, PageTurnLayout layout) =>
      side.isEven ? front(context, side ~/ 2) : back?.call(context, side ~/ 2);

  @override
  Object keyOf(int side, PageTurnLayout layout) => (side: side);

  /// In the single layout, the index of the side's sheet: the reader rests
  /// on fronts alone, so the sheets are the items.
  @override
  int itemOf(int side, PageTurnLayout layout) =>
      layout.isBook ? side : side ~/ 2;

  @override
  int itemCount(PageTurnLayout layout) => layout.isBook ? 2 * count : count;

  @override
  String describe(int side, PageTurnLayout layout) =>
      '${side.isEven ? 'the front' : 'the back'} of sheet ${side ~/ 2}';
}

import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../page_turn_direction.dart';
import '../page_turn_drag_progress.dart';
import '../page_turn_edge.dart';
import '../page_turn_inputs.dart';
import '../page_turn_painter.dart';
import '../page_turn_style.dart';
import 'page_turn_content.dart';
import 'page_turn_details.dart';
import 'page_turn_drag.dart';
import 'page_turn_drag_recognizer.dart';
import 'page_turn_drag_turn.dart';
import 'page_turn_layout.dart';

/// Controls a [PageTurnView]: reads the page it shows and turns its pages
/// from code.
///
/// Give the controller to one view. Listeners are told when [page],
/// [hasNextPage], [hasPreviousPage] or [isAttached] changes:
///
/// ```dart
/// ListenableBuilder(
///   listenable: controller,
///   builder: (context, _) => Text('Page ${controller.page + 1}'),
/// )
/// ```
///
/// It counts what its view was given: pages, or for a view of sheets
/// ([PageTurnView.sheets]) positions, the number of sheets turned. It
/// controls one view at a time, and keeps the reader's place from one view to
/// the next. Given to two views at once, it reports a [StateError] once the
/// frame is done.
///
/// [nextPage], [previousPage], [animateToPage] and [jumpToPage] throw a
/// [StateError] unless [isAttached], and change the view as `setState` does,
/// so call them outside a build. The futures they return complete when the
/// turn ends, or at once where no page turns.
class PageTurnController extends ChangeNotifier {
  /// Creates a controller that starts on [initialPage].
  ///
  /// Throws a [RangeError] if [initialPage] is negative.
  PageTurnController({this.initialPage = 0})
    : _page = initialPage,
      _readerPage = initialPage,
      _told = (initialPage, false, false, false) {
    RangeError.checkNotNegative(initialPage, 'initialPage');
  }

  /// The page the controller starts on, counted from 0.
  final int initialPage;

  /// The views built with the controller that are in the tree: one, but in
  /// the frame in which a view takes another's place.
  final List<_PageTurnViewState> _views = [];

  int _page;

  /// The page the reader is on, which a view built with the controller
  /// starts on: [page], or in a book the page beside it.
  int _readerPage;

  /// What the listeners were last told of ([_news]).
  (int, bool, bool, bool) _told;

  bool _disposed = false;

  /// The page the view shows, counted from 0 as the view counts: in a book of
  /// pages, the lower of the pages it shows; in a view of sheets, the
  /// position. 0 once a view that showed pages has none left. While a page
  /// turns, it is the page the turn started from.
  ///
  /// With no view, it is the page of the view last controlled, or
  /// [initialPage]. A view built with the controller starts, once it has
  /// pages, on the page the reader was on: this one, or in a book the page
  /// beside it. A view without the page beside it starts on this one, and one
  /// without this page throws a [RangeError]. Until then the view shows none
  /// and the controller keeps the reader's place, as pages may still be
  /// coming.
  int get page => _page;

  /// Whether the view has pages after those it shows ([page]); it changes
  /// when a turn ends. False while the controller controls no view, as before
  /// its view is built: listeners are told when that changes.
  bool get hasNextPage =>
      !_disposed && (_views.lastOrNull?._hasPageAfter ?? false);

  /// Whether the view has pages before those it shows ([page]), as
  /// [hasNextPage] tells of those after them.
  bool get hasPreviousPage =>
      !_disposed && (_views.lastOrNull?._hasPageBefore ?? false);

  /// Whether the controller can turn the pages now: it controls one view,
  /// whose last build did not throw, and is not disposed.
  bool get isAttached => !_disposed && _views.length == 1;

  /// Turns to the page after the one shown, or after the one a turn in
  /// progress ends on.
  Future<void> nextPage() => _view._turnBy(1);

  /// Turns to the page before the one shown, or before the one a turn in
  /// progress ends on.
  Future<void> previousPage() => _view._turnBy(-1);

  /// Turns straight to [page] in one turn, from the page a turn in progress
  /// ends on, without showing the pages in between. To a page shown, no page
  /// turns.
  ///
  /// Throws a [RangeError] if the view, as last built, has no page [page]: a
  /// page added since can be turned to after the next frame.
  Future<void> animateToPage(int page) => _view._turnTo(page);

  /// Shows [page] at once, with no turn, dropping a turn in progress. Throws a
  /// [RangeError] as [animateToPage] does.
  void jumpToPage(int page) => _view._jumpTo(page);

  static const _twoViews =
      'This PageTurnController was given to two PageTurnViews at once. A '
      'controller controls one view at a time.';

  /// The one view the controller controls.
  _PageTurnViewState get _view => switch (_views) {
    _ when _disposed => throw StateError(
      'This PageTurnController was used after it was disposed.',
    ),
    [final view] => view,
    [] => throw StateError(
      'This PageTurnController controls no PageTurnView. Give it to a '
      'PageTurnView, and turn pages once that view is built.',
    ),
    _ => throw StateError(_twoViews),
  };

  /// Takes control of [view], and the page it shows.
  void _attach(_PageTurnViewState view) {
    _views.add(view);
    _page = view._page;
    _readerPage = view._readerPage;
    if (_views.length == 1) return;
    // A view that takes another's place is built before that one is taken
    // out of the tree. A view still there once the frame is done is a second
    // view with this controller.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_views.length > 1) throw StateError(_twoViews);
    });
  }

  void _detach(_PageTurnViewState view) => _views.remove(view);

  /// What the listeners are told of.
  (int, bool, bool, bool) get _news =>
      (page, hasNextPage, hasPreviousPage, isAttached);

  /// Notifies the listeners if what they are told of has changed.
  void _tell() {
    final news = _news;
    if (_disposed || news == _told) return;
    _told = news;
    notifyListeners();
  }

  /// Tells the listeners ([_tell]) once this frame is done: they may rebuild
  /// widgets, which cannot happen during a build.
  void _tellAfterFrame() {
    if (_news == _told) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _tell());
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// A view of sheets of paper that turn like a book's or a notepad's.
///
/// ```dart
/// PageTurnView.builder(
///   itemCount: pages.length,
///   itemBuilder: (context, index) => BookPage(pages[index]),
/// )
/// ```
///
/// Every sheet has a front and a back. Give the view pages, built on demand
/// ([PageTurnView.builder]) or as a list ([PageTurnView.new]), and it lays
/// them onto sheets for its [layout]; or give it the sheets, both sides of
/// each ([PageTurnView.sheets]).
///
/// The view fills the space it is given, which must be bounded, and builds
/// only the sides it shows and those near them ([preloadPages]). While no
/// sheet turns, each side shown is an ordinary live widget, and a touch where
/// nothing takes one also reaches what lies behind the view; while a sheet
/// turns, no side takes touches. The reader turns the sheets by dragging them
/// ([drag]), as far as [maxTurnTo] allows, and a [PageTurnController] turns
/// them from code. Each side shown is an item of its own for a screen reader,
/// and with a [drag] the view offers a screen reader's scroll actions, which
/// turn one position on or back, where [maxTurnTo] gives 1, as
/// [PageTurnController.nextPage] and [PageTurnController.previousPage] do.
///
/// A turning sheet is drawn from pictures of its two sides, taken when the
/// turn is first drawn and again when the view's size, the screen's pixel
/// ratio or, where a picture holds plain paper, the [style]'s background
/// colour changes, so moving content does not move on the turning sheet. A
/// side that cannot be pictured, such as one holding a platform view on iOS
/// or the web, has the failure reported once for the turn, and the turn runs
/// undrawn. The sheet is drawn past the view's box: wrap the view in a
/// [ClipRect] to keep it inside. Where a side is see-through, what lies
/// behind the view shows through it, except through a turning sheet, which
/// shows the sides beneath it.
///
/// A setting that breaks its rule throws an [ArgumentError] naming it. Until
/// the view builds without an error, it is under no controller and turns no
/// sheet.
///
/// See also:
///
///  * [PageTurnController], which turns the pages from code.
///  * [PageTurnAnimation], the lower-level widget that draws one turn from
///    images you supply.
class PageTurnView extends StatefulWidget {
  /// Creates a view of the pages in [children].
  ///
  /// The pages are laid onto sheets as [PageTurnView.builder] lays them. Like
  /// `PageView`'s list of children, it suits a few pages known up front;
  /// [PageTurnView.builder] builds pages only as they are needed.
  PageTurnView({
    required List<Widget> children,
    this.controller,
    this.onPageChanged,
    this.onTurnStart,
    this.onTurnEnd,
    this.edge,
    this.layout = const PageTurnLayout.single(),
    this.drag = const PageTurnDrag(),
    this.maxTurnTo,
    this.preloadPages = 1,
    this.duration = const Duration(milliseconds: 650),
    this.curve = Curves.decelerate,
    this.style = const PageTurnStyle(),
    super.key,
  }) : _count = children.length,
       _pageBuilder = ((context, index) => children[index]),
       _frontBuilder = null,
       _backBuilder = null;

  /// Creates a view of [itemCount] pages, each built by [itemBuilder] when it
  /// is needed.
  ///
  /// The pages are laid onto sheets: in the single layout one to a sheet,
  /// whose back is plain paper; in the book two to a sheet, so that pages
  /// face each other ([PageTurnLayout.book]). Each page is given its side's
  /// box: all of the view, or in the book half of it.
  ///
  /// [itemCount] must not be negative; with 0 the view shows nothing. When it
  /// falls to or below the page shown, the view shows its last page, and a
  /// turn in progress that shows a page it has lost is dropped. An error
  /// [itemBuilder] throws is shown in place of the whole view.
  const PageTurnView.builder({
    required int itemCount,
    required IndexedWidgetBuilder itemBuilder,
    this.controller,
    this.onPageChanged,
    this.onTurnStart,
    this.onTurnEnd,
    this.edge,
    this.layout = const PageTurnLayout.single(),
    this.drag = const PageTurnDrag(),
    this.maxTurnTo,
    this.preloadPages = 1,
    this.duration = const Duration(milliseconds: 650),
    this.curve = Curves.decelerate,
    this.style = const PageTurnStyle(),
    super.key,
  }) : _count = itemCount,
       _pageBuilder = itemBuilder,
       _frontBuilder = null,
       _backBuilder = null;

  /// Creates a view of [sheetCount] sheets, each side built when it is
  /// needed: [frontBuilder] builds a sheet's front, and [backBuilder] its
  /// back. A side a builder leaves null, and every back where [backBuilder] is
  /// null, is plain paper in the [style]'s background colour. Plain paper has
  /// the outline of its sheet's other side: it is drawn wherever that side
  /// paints, mirrored, and fills its box where that side is plain too or
  /// holds a platform view, lying flat and turning alike. Each pictured side
  /// supplies its own coverage, including the shadow while turning. A plain
  /// side lying flat stops a touch anywhere in its box. While a plain side is
  /// shown or turns, its sheet's other side is kept built for it, out of
  /// sight as [preloadPages] keeps one.
  ///
  /// In the single layout a sheet's back is seen while the sheet turns. In
  /// the book, a turned sheet lies back up facing the next sheet's front
  /// ([PageTurnLayout.book]). The controller, [onPageChanged], the turn
  /// callbacks, [maxTurnTo] and screen readers count positions: the number of
  /// sheets turned.
  ///
  /// [sheetCount] must not be negative; with 0 the view shows nothing. When the
  /// view no longer has the position shown, it shows its last position, and a
  /// turn in progress that shows a sheet it has lost is dropped. An error a
  /// builder throws is shown in place of the whole view.
  const PageTurnView.sheets({
    required int sheetCount,
    required NullableIndexedWidgetBuilder frontBuilder,
    NullableIndexedWidgetBuilder? backBuilder,
    this.controller,
    this.onPageChanged,
    this.onTurnStart,
    this.onTurnEnd,
    this.edge,
    this.layout = const PageTurnLayout.single(),
    this.drag = const PageTurnDrag(),
    this.maxTurnTo,
    this.preloadPages = 1,
    this.duration = const Duration(milliseconds: 650),
    this.curve = Curves.decelerate,
    this.style = const PageTurnStyle(),
    super.key,
  }) : _count = sheetCount,
       _pageBuilder = null,
       _frontBuilder = frontBuilder,
       _backBuilder = backBuilder;

  final int _count;
  final IndexedWidgetBuilder? _pageBuilder;
  final NullableIndexedWidgetBuilder? _frontBuilder;
  final NullableIndexedWidgetBuilder? _backBuilder;

  /// What the view shows: pages, or the sheets [PageTurnView.sheets] was
  /// given.
  PageTurnContent get _content => switch (_pageBuilder) {
    final pageBuilder? => PageTurnPages(_count, pageBuilder),
    null => PageTurnSheets(_count, _frontBuilder!, _backBuilder),
  };

  /// Reads the page shown and turns the pages from code. The view starts on
  /// its [PageTurnController.page], and given another controller later keeps
  /// the page it shows. Without one, the view starts on the first page.
  final PageTurnController? controller;

  /// Called with the page shown ([PageTurnController.page]) when it changes:
  /// by a turn, a jump, a lost page or a change of [layout].
  final ValueChanged<int>? onPageChanged;

  /// Called when a sheet starts to turn: by a drag as the view claims it, by
  /// [controller], or by a screen reader ([PageTurnStartDetails.cause]). Each
  /// turn that starts ends once while the view lives ([onTurnEnd]).
  final ValueChanged<PageTurnStartDetails>? onTurnStart;

  /// Called when a turn ends: landed or fallen back
  /// ([PageTurnEndDetails.completed]), or dropped, as when the layout, the
  /// edge or the kind of content (pages or sheets) changes, a side the turn
  /// shows is lost, [PageTurnController.jumpToPage] shows a page, or the build
  /// throws.
  ///
  /// It comes after [onPageChanged] and the controller's listeners are told of
  /// the page a turn lands on, and before the start of a turn that takes its
  /// place, even one these callbacks start; for a turn dropped as the view is
  /// built, once the frame is done. A view disposed mid-turn tells of no end.
  ///
  /// Each callback is given the change it is told of, and the controller
  /// gives the view as it is now: once a callback has turned the pages,
  /// [PageTurnController.page] is no longer [PageTurnEndDetails.page], and
  /// the listeners are told only of where the view is by then.
  final ValueChanged<PageTurnEndDetails>? onTurnEnd;

  /// The edge the sheets turn over: the book's spine or the pad's binding,
  /// which in the book layout runs through the middle of the view. When null,
  /// the edge the reading direction starts from, which needs a
  /// [Directionality] above the view. A turn in progress when it changes is
  /// dropped.
  final PageTurnEdge? edge;

  /// How the sheets are laid out: one at a time, the default, or as an open
  /// book ([PageTurnLayout.book]). When it changes, the view goes on showing
  /// the reader's page (for sheets, the position, or the last the new layout
  /// has), and a turn in progress is dropped.
  final PageTurnLayout layout;

  /// The reader's drag and its settings ([PageTurnDrag]), or null for a view
  /// that takes no drags and offers a screen reader no scroll actions; a
  /// sheet a finger holds then falls back. Defaults to the standard drag.
  ///
  /// One finger turns a sheet: toward the side of [edge] to go forward, the
  /// other way to go back. While it holds the sheet, other fingers go to the
  /// widgets around the view. The view claims a drag along the turn as soon as
  /// a scrolling widget would, and one across it only where no widget that
  /// scrolls that way claims it first. It leaves a drag with no page to turn
  /// toward to the widgets around it, such as an enclosing [PageView]. A
  /// pointer that scrolling widgets do not drag with, such as a mouse by
  /// default ([ScrollConfiguration]), is claimed as far on as a finger. Where
  /// the view loses its size, a held sheet falls back at once and the rest of
  /// that drag turns nothing.
  final PageTurnDrag? drag;

  /// How far the reader may turn toward a page, from 0 to 1: at 1 the turn
  /// can land on it, at 0 the sheet shown stays flat, and in between a drag
  /// turns the sheet no further than that share and it falls back. Null lets
  /// the reader turn all the way. It does not limit [controller]'s turns.
  ///
  /// It is called with the page a reader's turn would go to, as the
  /// controller counts it: as the view is built, for the pages a screen
  /// reader could turn to and the page a held sheet turns to; as a drag is
  /// about to be claimed; and as a screen reader's turn starts. A view
  /// without a [drag] never calls it. So it must be cheap and free of side
  /// effects, and the view rebuilt when it changes. A sheet a finger holds
  /// takes the limit the view is rebuilt with at once: it goes no further
  /// than it, moving back to it where it is past it, and turns on when let
  /// go only where it is 1. A screen reader is offered a turn only where it
  /// gives 1, and a drag toward a page where it gives 0 is not claimed. A
  /// value outside 0 to 1 throws an [ArgumentError].
  final double Function(int page)? maxTurnTo;

  /// How many positions on each side of the one shown are kept ready, out of
  /// sight: a position is what the view shows together, one sheet or two
  /// facing sides. The sides shown there, and those a turn there would show,
  /// stay built and keep their state. Out of sight their animations are
  /// paused ([TickerMode]), and run on from where they would be once shown,
  /// though timers and streams carry on; a side a turn brings in on its sheet
  /// is pictured with its animations where they paused. Out of sight they
  /// also take no touches or keyboard focus. With 0, a side is built only
  /// when shown or turned, or when the plain side across its sheet is shown
  /// or turned, and one a turn shows first is pictured as it first paints,
  /// without content that arrives later. Must not be negative. Defaults to 1.
  final int preloadPages;

  /// How long a turn that runs on its own takes: all of it from the
  /// controller or a screen reader, its share for a sheet let go part-way.
  /// Where less motion is asked for ([MediaQuery.disableAnimationsOf]), such a
  /// turn ends at once. Must not be negative. Defaults to 650 milliseconds.
  final Duration duration;

  /// The curve a turn that runs on its own follows. Defaults to
  /// [Curves.decelerate].
  final Curve curve;

  /// How the turning sheet is drawn: the colour of its back, how tightly it
  /// curls and its shadows. Its background colour is also the colour of
  /// plain paper ([PageTurnView.sheets]). Defaults to
  /// [PageTurnStyle.defaults].
  final PageTurnStyle style;

  @override
  State<PageTurnView> createState() => _PageTurnViewState();
}

class _PageTurnViewState extends State<PageTurnView>
    with SingleTickerProviderStateMixin {
  /// The progress of the turn on screen, from 0 to 1: set by the drag while a
  /// finger holds the sheet, and run to 1 or back to 0 once the turn is on
  /// its own.
  late final AnimationController _progress;

  /// The position shown, or the one the turn in progress started from: the
  /// number of sheets turned ([PageTurnLayoutSheets]).
  int _position = 0;

  /// The page shown at [_position], as the app counts it
  /// ([PageTurnContent.pageAt]). The controller mirrors it.
  int _page = 0;

  /// The page the reader is on, which a change of layout keeps shown: one of
  /// the pages at [_position]. It is the page the view started on or was
  /// asked to show, or else the lowest page there.
  int _readerPage = 0;

  /// Whether the view has shown the page it starts on: once it has pages.
  bool _started = false;

  /// The controller the view is under: the widget's, from the build in which
  /// the view's settings and the page it starts on pass, and none while they
  /// do not.
  PageTurnController? _controller;

  /// The turn in progress, if a sheet is turning.
  _Turn? _turn;

  /// What the view shows, as the widget gives it.
  late PageTurnContent _content;

  PageTurnEdge get _edge =>
      widget.edge ??
      (Directionality.of(context) == TextDirection.rtl
          ? PageTurnEdge.right
          : PageTurnEdge.left);

  bool get _hasPageAfter => _positionNextTo(_position, 1) != null;

  bool get _hasPageBefore => _positionNextTo(_position, -1) != null;

  @override
  void initState() {
    super.initState();
    _content = widget._content;
    // Less motion is read from the MediaQuery alone ([_settle]), which
    // carries the device's setting unless the app sets its own.
    _progress = AnimationController(
      vsync: this,
      animationBehavior: AnimationBehavior.preserve,
    );
  }

  @override
  void didUpdateWidget(PageTurnView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _content = widget._content;
  }

  @override
  void dispose() {
    _leaveController();
    _dropTurn();
    _progress.dispose();
    super.dispose();
  }

  /// Throws an [ArgumentError] naming a setting of the widget's that breaks
  /// its rule.
  void _checkSettings() {
    _content.validate();
    RangeError.checkNotNegative(widget.preloadPages, 'preloadPages');
    if (widget.duration.isNegative) {
      throw ArgumentError.value(
        widget.duration,
        'duration',
        'Must not be negative.',
      );
    }
    widget.drag?.validate();
    widget.style.validate();
  }

  /// Shows [position], whose page the controller mirrors, with the reader on
  /// [readerPage], one of its pages, or else its lowest.
  void _show(int position, {int? readerPage}) {
    final layout = widget.layout;
    _position = position;
    _page = _content.positions(layout) == null
        ? 0
        : _content.pageAt(position, layout);
    _readerPage = readerPage ?? _page;
    _controller
      ?.._page = _page
      .._readerPage = _readerPage;
  }

  /// Leaves the controller the view is under, if it is under one. Its
  /// listeners are told once this frame is done.
  void _leaveController() {
    _controller?._detach(this);
    _controller?._tellAfterFrame();
    _controller = null;
  }

  /// Brings the view in line with the settings [_checkSettings] has passed:
  /// its first page, its controller, the turn in progress (dropped as
  /// [PageTurnView.onTurnEnd] says) and the reader's page. The app is told
  /// once this frame is done, as its listeners may rebuild widgets.
  void _keepInLine() {
    final content = _content;
    final layout = widget.layout;
    final edge = _edge;
    final positions = content.positions(layout);
    final pageCount = content.pageCount(layout);
    if (!_started) {
      final start = widget.controller?.page ?? 0;
      final reader = widget.controller?._readerPage ?? start;
      if (pageCount > 0) {
        RangeError.checkValidIndex(start, null, 'controller.page', pageCount);
        final readerPage = reader < pageCount ? reader : start;
        _show(content.positionOf(readerPage, layout), readerPage: readerPage);
        _started = true;
      } else {
        // No pages yet, as they may still be coming: the view shows none and
        // keeps the reader's place to start on.
        _page = start;
        _readerPage = reader;
      }
    }
    if (!identical(_controller, widget.controller)) {
      _leaveController();
      _controller = widget.controller?.._attach(this);
    }
    final turn = _turn;
    final dropped =
        turn != null &&
        (turn.edge != edge ||
            turn.layout != layout ||
            turn.ofSheets != content is PageTurnSheets ||
            turn.sides.any((side) => !content.has(side, layout))) &&
        _dropTurn();
    if (widget.drag == null) _stopDrag();
    final page = _page;
    if (_started) {
      _readerPage = math.min(_readerPage, math.max(pageCount - 1, 0));
      _show(
        positions == null ? 0 : content.positionOf(_readerPage, layout),
        readerPage: _readerPage,
      );
    }
    _notifyAfterFrame([
      if (_page != page) _pageNotice() else () => _controller?._tell(),
      if (dropped) ..._endNotices(completed: false),
    ]);
  }

  /// The notices for the app given while others are being told ([_notify]).
  final _notices = Queue<VoidCallback>();

  /// Whether the notices are being told.
  bool _notifying = false;

  /// Tells the app [notices], those of one change, in order, after every
  /// notice given before them, so the app hears of changes in the order they
  /// happened even where a listener changes the view. An error a listener
  /// throws is reported, and the notices after it are told all the same.
  void _notify(Iterable<VoidCallback> notices) {
    _notices.addAll(notices);
    if (_notifying) return;
    _notifying = true;
    while (_notices.isNotEmpty) {
      final notice = _notices.removeFirst();
      try {
        notice();
      } catch (error, stack) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'page_turn_animation',
            context: ErrorDescription(
              'while telling the app of a change of a PageTurnView',
            ),
          ),
        );
      }
    }
    _notifying = false;
  }

  /// Gives the app [notices] of a change made as the view is built, told
  /// once this frame is done ([_notify]), or sooner where the view tells of
  /// a later change first, after them.
  void _notifyAfterFrame(Iterable<VoidCallback> notices) {
    _notices.addAll(notices);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _notify(const []);
    });
  }

  /// The notice of the page shown now: to [PageTurnView.onPageChanged] first,
  /// then to the controller's listeners, who are told of the view as it is
  /// when the notice is told.
  VoidCallback _pageNotice() {
    final page = _page;
    return () {
      widget.onPageChanged?.call(page);
      _controller?._tell();
    };
  }

  /// The notice of [turn]'s start by [cause] ([PageTurnView.onTurnStart]).
  VoidCallback _startNotice(_Turn turn, PageTurnCause cause) {
    final layout = widget.layout;
    final details = PageTurnStartDetails(
      from: _content.pageAt(turn.from, layout),
      to: _content.pageAt(turn.to, layout),
      cause: cause,
    );
    return () => widget.onTurnStart?.call(details);
  }

  /// The notices of the end of a turn that has [completed], or not, with the
  /// page now shown ([PageTurnView.onTurnEnd]): after the notice of the page
  /// it landed on ([_pageNotice]).
  List<VoidCallback> _endNotices({required bool completed}) {
    final details = PageTurnEndDetails(page: _page, completed: completed);
    return [
      if (completed) _pageNotice(),
      () => widget.onTurnEnd?.call(details),
    ];
  }

  /// The position [delta] (1 or -1) on from [position], or null if none.
  int? _positionNextTo(int position, int delta) {
    final positions = _content.positions(widget.layout);
    final next = position + delta;
    return positions != null &&
            next >= positions.first &&
            next <= positions.last
        ? next
        : null;
  }

  /// [_positionNextTo] the position shown, or the one the turn in progress
  /// ends on.
  int? _positionBy(int delta) =>
      _positionNextTo(_turn?.endsOn ?? _position, delta);

  Future<void> _turnBy(int delta) {
    final position = _positionBy(delta);
    return position == null
        ? Future<void>.value()
        : _turnToPosition(position, cause: PageTurnCause.controller);
  }

  /// [_positionBy], where the reader may turn all the way to it.
  int? _readerPositionBy(int delta) {
    final position = _positionBy(delta);
    return position != null && _maxTurnTo(position) == 1 ? position : null;
  }

  /// A screen reader's scroll action turning to [_readerPositionBy], or null
  /// where there is none or the view takes no drags.
  VoidCallback? _readerTurn(int delta) {
    if (widget.drag == null || _readerPositionBy(delta) == null) return null;
    return () {
      final position = _readerPositionBy(delta);
      if (position != null) {
        _turnToPosition(position, cause: PageTurnCause.screenReader);
      }
    };
  }

  double _maxTurnTo(int position) {
    final content = _content;
    final page = content.pageAt(position, widget.layout);
    final limit = widget.maxTurnTo?.call(page) ?? 1.0;
    if (!(limit >= 0 && limit <= 1)) {
      throw ArgumentError.value(
        limit,
        'maxTurnTo',
        'Must give a value from 0 to 1 inclusive; this is for '
            '${content.pageNoun} $page.',
      );
    }
    return limit;
  }

  /// Turns to where [page] is shown, for the controller.
  Future<void> _turnTo(int page) {
    _checkPage(page);
    return _turnToPosition(
      _content.positionOf(page, widget.layout),
      readerPage: page,
      cause: PageTurnCause.controller,
    );
  }

  /// Turns to [position] in a turn that runs on its own, started by [cause],
  /// putting the reader on [readerPage] there, or else on its lowest page. A
  /// turn in progress ends at once first.
  Future<void> _turnToPosition(
    int position, {
    required PageTurnCause cause,
    int? readerPage,
  }) {
    final ended = _endTurn();
    _Turn? started;
    if (position != _position) {
      started = _startTurn(position, readerPage: readerPage);
      _settle(started, completes: true);
    } else {
      _show(position, readerPage: readerPage);
    }
    _notify([
      if (ended != null) ..._endNotices(completed: ended),
      if (started != null) _startNotice(started, cause),
    ]);
    return started?.done.future ?? Future<void>.value();
  }

  /// Throws a [RangeError] if the view, as it was last built, has no page
  /// [page].
  void _checkPage(int page) {
    final content = _content;
    final count = content.pageCount(widget.layout);
    if (page >= 0 && page < count) return;
    final noun = content.pageNoun;
    throw RangeError.range(
      page,
      0,
      count - 1,
      'page',
      'The PageTurnView was last built with $count ${noun}s. A $noun added '
          'since can be turned to once the view has been built with it, '
          'after the next frame',
    );
  }

  /// Shows [page] with no turn, dropping a turn in progress.
  void _jumpTo(int page) {
    _checkPage(page);
    final dropped = _dropTurn();
    final shown = _page;
    setState(
      () => _show(_content.positionOf(page, widget.layout), readerPage: page),
    );
    _notify([
      if (_page != shown) _pageNotice(),
      if (dropped) ..._endNotices(completed: false),
    ]);
  }

  Rect _boxOf(int side, Size size) =>
      widget.layout.boxOf(side, _edge).inView(size);

  /// Starts a turn from the position shown to [to], its sheet lying flat:
  /// one for the reader's drag that grips the view at [grip], no further than
  /// [limit], or with no drag, one to run on its own ([_settle]). Landing on
  /// [to], it puts the reader on [readerPage], or else on its lowest page.
  _Turn _startTurn(int to, {Offset? grip, double limit = 1, int? readerPage}) {
    final content = _content;
    final layout = widget.layout;
    final sheet = layout.sheetFor(
      from: _position,
      to: to,
      edge: _edge,
      dragged: grip != null,
    );
    final turn = _Turn(
      from: _position,
      to: to,
      edge: _edge,
      layout: layout,
      ofSheets: content is PageTurnSheets,
      sides: layout
          .sidesOfTurn(_position, to)
          .where((side) => content.has(side, layout))
          .toSet(),
      sheet: sheet,
      // A drag goes the way its sheet turns: toward the edge of a sheet that
      // turns forward over it.
      drag: grip == null
          ? null
          : PageTurnDragTurn.begin(
              edge: sheet.edge,
              towardHinge: sheet.direction == PageTurnDirection.forward,
              completionAngle: sheet.completionAngle,
              page: _boxOf(sheet.face, context.size!),
              grip: grip,
              style: widget.style,
              freeEdgeGrip: widget.drag!.freeEdgeGrip,
            ),
      limit: limit,
      readerPage: readerPage,
    );
    _progress.value = 0;
    setState(() => _turn = turn);
    return turn;
  }

  /// Lets [turn] run on its own from where it is: on to the position it turns
  /// to if it [completes], or back to the one it started from. Its lean eases
  /// out on the way ([PageTurnDragProgress.settlingLean]).
  void _settle(_Turn turn, {required bool completes}) {
    turn.settling = (
      releasedAt: _progress.value,
      settlesAt: completes ? 1.0 : 0.0,
    );
    _progress.duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : widget.duration;
    final settled = completes
        ? _progress.animateTo(1, curve: widget.curve)
        : _progress.animateBack(0, curve: widget.curve);
    // The future completes only if the turn runs to its end; a turn ended
    // before that has been taken down by whatever ended it.
    settled.then((_) {
      if (identical(_turn, turn)) _notify(_endNotices(completed: _endTurn()!));
    });
  }

  /// Ends the turn in progress at once on [_Turn.endsOn], and gives whether
  /// it landed on [_Turn.to]; null with no turn. The caller tells of the end
  /// once it has made its own changes, so a callback finds the view as the
  /// caller leaves it.
  bool? _endTurn() {
    final turn = _turn;
    if (turn == null) return null;
    final position = turn.endsOn;
    _dropTurn();
    final completed = position == turn.to;
    setState(() {
      if (completed) _show(position, readerPage: turn.readerPage);
    });
    return completed;
  }

  /// Takes down the turn in progress, leaving the position shown as it is,
  /// and gives whether a sheet was turning. The caller rebuilds the view, and
  /// tells of the turn's end where the view lives on.
  bool _dropTurn() {
    final turn = _turn;
    if (turn == null) return false;
    _turn = null;
    _progress.stop();
    turn.done.complete();
    return true;
  }

  /// The position a drag that has [moved] turns to, one on or back, and how
  /// far the reader may turn toward it. Null where there is none or the
  /// reader may not turn toward it at all: the view does not claim the drag.
  ({int to, double limit})? _dragTarget(Offset moved) {
    final to = _positionBy(
      PageTurnDragTurn.goesAwayFrom(_edge, moved) ? -1 : 1,
    );
    if (to == null) return null;
    final limit = _maxTurnTo(to);
    return limit == 0 ? null : (to: to, limit: limit);
  }

  /// Starts the turn of the drag claimed at [at] by [moved], toward its
  /// target ([_dragTarget]), ending a turn in progress first. A view with no
  /// size has no length to measure the drag by, and starts none.
  void _startDragTurn(Offset at, Offset moved) {
    if (context.size!.isEmpty) return;
    final target = _dragTarget(moved);
    if (target == null) return;
    final ended = _endTurn();
    final started = _startTurn(target.to, grip: at, limit: target.limit);
    _notify([
      if (ended != null) ..._endNotices(completed: ended),
      _startNotice(started, PageTurnCause.drag),
    ]);
  }

  /// Sets the turn a finger holds to the progress and lean the move gives it,
  /// no further than the reader may turn it.
  void _onDragUpdate(DragUpdateDetails details) {
    final size = context.size!;
    final turn = _turn;
    final drag = turn?.heldBy;
    if (turn == null || drag == null) return;
    final pull = drag.move(
      details.delta,
      _boxOf(turn.sheet.face, size).size,
      widget.drag!,
      widget.style,
    );
    // Setting the progress redraws the sheet, with the lean set before it,
    // even where the progress stays as it was.
    turn
      ..pullLean = pull.leanAngle
      ..pulled = pull.progress;
    _progress.value = math.min(pull.progress, turn.limit);
  }

  /// Lets the turn the finger held run on, or back. A sheet the reader may
  /// not turn all the way falls back.
  void _onDragEnd(DragEndDetails details) {
    final size = context.size!;
    final turn = _turn;
    final drag = turn?.heldBy;
    if (turn == null || drag == null) return;
    _settle(
      turn,
      completes:
          turn.limit == 1 &&
          drag.completes(
            details.velocity,
            _boxOf(turn.sheet.face, size).size,
            widget.drag!,
          ),
    );
  }

  /// Lets a sheet a finger holds fall back, and the rest of the drag turn
  /// nothing.
  void _stopDrag() {
    final turn = _turn;
    if (turn != null && turn.heldBy != null) _settle(turn, completes: false);
  }

  /// Gives a sheet a finger holds the limit the view is built with: the view
  /// is rebuilt when it changes.
  void _limitHeldTurn() {
    final turn = _turn;
    if (turn == null || turn.heldBy == null) return;
    turn.limit = _maxTurnTo(turn.to);
    final shown = math.min(turn.pulled, turn.limit);
    if (shown != _progress.value) _progress.value = shown;
  }

  /// Ends a held turn at once, fallen back: the view has lost its size, so
  /// the turn can be neither shown nor measured. The rest of the drag turns
  /// nothing.
  void _endHeldTurn() {
    if (_turn?.heldBy == null) return;
    _notify(_endNotices(completed: _endTurn()!));
  }

  /// Calls [_endHeldTurn] once the frame the view lost its size in is done.
  void _onLostSize() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _endHeldTurn();
    });
  }

  @override
  Widget build(BuildContext context) {
    try {
      _checkSettings();
      _keepInLine();
      _limitHeldTurn();
      return _buildSides();
    } catch (_) {
      // Until it is built without an error, the view is under no controller
      // and turns no sheet.
      _leaveController();
      if (_dropTurn()) _notifyAfterFrame(_endNotices(completed: false));
      rethrow;
    }
  }

  /// The view's sides, for the settings [_checkSettings] has passed.
  Widget _buildSides() {
    final content = _content;
    final layout = widget.layout;
    final positions = content.positions(layout);
    if (positions == null) return const SizedBox.expand();
    final turn = _turn;
    // The scroll actions that turn the sheets: the way a drag forward goes to
    // the next page, and the other way back.
    final (forward, back) = (_readerTurn(1), _readerTurn(-1));
    final (toStart, toEnd) = _edge.requiresCoordinateFlip
        ? (back, forward)
        : (forward, back);
    // The sides shown: those at the position shown and those the turn in
    // progress shows.
    final shown = {
      ...layout.sidesAt(_position),
      if (turn != null) ...layout.sidesOfTurn(turn.from, turn.to),
    }.where((side) => content.has(side, layout)).toSet();
    // Each side's widget, built once: null for plain paper.
    final widgets = <int, Widget?>{};
    Widget? widgetOf(int side) =>
        widgets.putIfAbsent(side, () => content.build(context, side, layout));
    // The sides that lend an outline: a plain side is drawn in the outline
    // of its sheet's other side, which is kept built for it, unless that side
    // turns with it, as a sheet turning alone does. A turning side the
    // content does not have, as a back in the single layout without a back
    // builder, is plain paper too.
    bool isPlainSide(int side) =>
        !content.has(side, layout) || widgetOf(side) == null;
    final lending = <int>{};
    for (final side in {...shown, ?turn?.sheet.face, ?turn?.sheet.back}) {
      final other = otherSideOf(side);
      if (other != turn?.sheet.face &&
          other != turn?.sheet.back &&
          isPlainSide(side) &&
          !isPlainSide(other)) {
        lending.add(other);
      }
    }
    // The sides a turn to a position within preloadPages would show.
    final preloaded = <int>{};
    final reach = widget.preloadPages;
    for (
      var position = math.max(positions.first, _position - reach);
      position <= math.min(positions.last, _position + reach);
      position++
    ) {
      preloaded.addAll(layout.sidesOfTurn(_position, position));
    }
    preloaded.removeWhere((side) {
      return !content.has(side, layout) ||
          shown.contains(side) ||
          lending.contains(side);
    });
    final firstShown = layout
        .sidesAt(_position)
        .firstWhere((side) => content.has(side, layout));
    return RawGestureDetector(
      // A drag can start where no side lies, and a touch there also reaches
      // what lies behind the view.
      behavior: HitTestBehavior.translucent,
      gestures: {
        if (widget.drag != null)
          PageTurnDragRecognizer:
              GestureRecognizerFactoryWithHandlers<PageTurnDragRecognizer>(
                () => PageTurnDragRecognizer(debugOwner: this),
                (recognizer) => recognizer
                  ..edge = _edge
                  ..scrollDevices = ScrollConfiguration.of(context).dragDevices
                  ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context)
                  ..canDrag = ((moved) => _dragTarget(moved) != null)
                  ..onClaim = _startDragTurn
                  ..onUpdate = _onDragUpdate
                  ..onEnd = _onDragEnd
                  ..onPointerCancel = _stopDrag,
              ),
      },
      child: _Sides(
        turn: turn,
        progress: _progress,
        edge: _edge,
        style: widget.style,
        semantics: (
          index: content.itemOf(firstShown, layout),
          page: _page,
          lastPage: content.pageAt(positions.last, layout),
          itemCount: content.itemCount(layout),
          toStart: toStart,
          toEnd: toEnd,
        ),
        describe: (side) => content.describe(side, layout),
        onLostSize: _onLostSize,
        children: [
          // Out of sight: the preloaded sides that are not shown.
          for (final side in preloaded)
            _buildSide(side, widgetOf(side), offstage: true),
          // Not shown themselves: the sides that lend their outline.
          for (final side in lending)
            _buildSide(side, widgetOf(side), lends: true),
          // The sides shown. Through a turn, those it turns are not drawn
          // where they lie: the sheet is drawn from their pictures.
          for (final side in shown)
            _buildSide(
              side,
              widgetOf(side),
              lent: lending.contains(otherSideOf(side)),
            ),
        ],
      ),
    );
  }

  /// The side [side], whose widget is [built]: null for plain paper. It is
  /// kept as the same element whether it is out of sight ([offstage]), lends
  /// its outline to the plain side across its sheet ([lends]), is shown or is
  /// turning, so it keeps its state from one to the next. A plain side that
  /// is [lent] an outline is left empty, and the outline drawn in its box.
  Widget _buildSide(
    int side,
    Widget? built, {
    bool offstage = false,
    bool lends = false,
    bool lent = false,
  }) {
    final content = _content;
    final layout = widget.layout;
    return _SideAt(
      key: ValueKey<Object>(content.keyOf(side, layout)),
      side: side,
      blank: built == null,
      lends: lends,
      // An outline is drawn where the plain side lies.
      box: layout.boxOf(lends ? otherSideOf(side) : side, _edge),
      child: Offstage(
        offstage: offstage,
        child: TickerMode(
          enabled: !offstage && !lends,
          child: ExcludeFocus(
            excluding: offstage || lends,
            // The boundary keeps a side that lies flat from being repainted as
            // the sheet turns, and a side's own repaints from repainting the
            // others.
            child: RepaintBoundary(
              // While a sheet turns, no side takes touches: those it turns are
              // pictures, and it covers part of the others. A touch on a side
              // stops at it, short of what lies behind the view. A side that
              // lends its outline takes none either, and stops those on the
              // plain side, whose box it lies in.
              child: AbsorbPointer(
                absorbing: _turn != null || lends,
                // A side is an item of its own for a screen reader, at its
                // index among the view's.
                child: Semantics(
                  container: true,
                  child: IndexedSemantics(
                    index: content.itemOf(side, layout),
                    child:
                        built ??
                        (lent
                            ? const SizedBox.expand()
                            : ColoredBox(color: widget.style.backgroundColor)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One turn of the view, from the position shown to another.
class _Turn {
  _Turn({
    required this.from,
    required this.to,
    required this.edge,
    required this.layout,
    required this.ofSheets,
    required this.sides,
    required this.sheet,
    required this.drag,
    required this.limit,
    required this.readerPage,
  });

  /// The positions the turn goes from and to.
  final int from, to;

  /// The view's edge, layout and kind of content (sheets, or pages) when the
  /// turn started: a change of any drops the turn.
  final PageTurnEdge edge;
  final PageTurnLayout layout;
  final bool ofSheets;

  /// The sides the turn showed as it started
  /// ([PageTurnLayoutSheets.sidesOfTurn]): the loss of one drops it.
  final Set<int> sides;

  /// What the turn turns.
  final PageTurnSheet sheet;

  /// The reader's drag that turns the sheet, if one does. Null for a turn
  /// that runs on its own from its start, which is drawn from the middle of
  /// the free edge.
  final PageTurnDragTurn? drag;

  /// How far the drag may turn the sheet, from 0 to 1, as the view was last
  /// built ([PageTurnView.maxTurnTo]); 1 for a turn that runs on its own.
  double limit;

  /// The progress the drag's pull gives the turn, before [limit].
  double pulled = 0;

  /// The page the reader is on once the turn lands on [to], or null for its
  /// lowest page.
  final int? readerPage;

  /// The lean angle the drag's pull gives the turn, in degrees.
  double pullLean = PageTurnInputs.standardLeanAngle;

  /// Once the turn runs on its own, from its start or from when the finger
  /// lets go: the progress it was let go at, and the progress it settles at,
  /// 1 on the position it turns to or 0 back on the one it started from.
  ({double releasedAt, double settlesAt})? settling;

  /// Completes when the turn ends, however it ends.
  final Completer<void> done = Completer<void>();

  /// The drag whose finger holds the sheet, if one does.
  PageTurnDragTurn? get heldBy => settling == null ? drag : null;

  /// The position the turn ends on if it is ended at once: the one it is
  /// settling at, or, while a finger holds it, the one it started from.
  int get endsOn => settling?.settlesAt == 1 ? to : from;

  /// The lean angle the sheet is drawn with at [progress], in degrees: the
  /// pull's while a finger holds the sheet, easing out as the turn settles
  /// once it is on its own.
  double leanAngleAt(double progress) {
    final settling = this.settling;
    if (settling == null) return pullLean;
    return PageTurnDragProgress.settlingLean(
      leanAngle: pullLean,
      releasedAt: settling.releasedAt,
      settlesAt: settling.settlesAt,
      progress: progress,
    );
  }
}

/// What a screen reader is told of the view: the item [index] of
/// [itemCount] first shown, the [page] shown among pages from 0 to
/// [lastPage], and the scroll actions that turn toward the start of the
/// view's axis ([toStart]) and toward its end ([toEnd]).
typedef _SidesSemantics = ({
  int index,
  int page,
  int lastPage,
  int itemCount,
  VoidCallback? toStart,
  VoidCallback? toEnd,
});

/// The view's sides, each in its box ([_SideAt]), and over them the sheet of
/// the [turn] in progress, drawn from pictures of the sides it turns.
class _Sides extends MultiChildRenderObjectWidget {
  const _Sides({
    required this.turn,
    required this.progress,
    required this.edge,
    required this.style,
    required this.semantics,
    required this.describe,
    required this.onLostSize,
    required super.children,
  });

  final _Turn? turn;

  /// How far the sheet is turned, from 0 to 1: the same animation for the
  /// life of the view. The sheet is redrawn on each change of it.
  final Animation<double> progress;

  /// The edge the view's sheets turn over.
  final PageTurnEdge edge;

  final PageTurnStyle style;

  final _SidesSemantics semantics;

  /// A side as an error names it.
  final String Function(int side) describe;

  /// Called when the view loses its size, during layout.
  final VoidCallback onLostSize;

  @override
  MultiChildRenderObjectElement createElement() => _SidesElement(this);

  @override
  _RenderSides createRenderObject(BuildContext context) => _RenderSides(
    turn: turn,
    progress: progress,
    edge: edge,
    style: style,
    semantics: semantics,
    describe: describe,
    onLostSize: onLostSize,
    devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
  );

  @override
  void updateRenderObject(BuildContext context, _RenderSides renderObject) {
    assert(identical(renderObject.progress, progress));
    renderObject
      ..turn = turn
      ..edge = edge
      ..style = style
      ..semantics = semantics
      ..describe = describe
      ..onLostSize = onLostSize
      ..devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
  }
}

class _SidesElement extends MultiChildRenderObjectElement {
  _SidesElement(_Sides super.widget);

  // A side that lends its outline is not on stage itself.
  @override
  void debugVisitOnstageChildren(ElementVisitor visitor) {
    for (final child in children) {
      if (!(child.widget as _SideAt).lends) visitor(child);
    }
  }
}

/// Has [_Sides] lay its child out as [side], in its [box] of the view. A
/// [blank] one is plain paper. One that [lends] its outline is not drawn
/// itself: its outline is, as the plain side across its sheet, in whose box
/// it lies.
class _SideAt extends ParentDataWidget<_SideParentData> {
  const _SideAt({
    required this.side,
    required this.blank,
    required this.lends,
    required this.box,
    required super.child,
    super.key,
  });

  final int side;
  final bool blank;
  final bool lends;
  final PageTurnSideBox box;

  @override
  void applyParentData(RenderObject renderObject) {
    final parentData = renderObject.parentData! as _SideParentData;
    if (parentData.side == side &&
        parentData.blank == blank &&
        parentData.lends == lends &&
        parentData.box == box) {
      return;
    }
    parentData
      ..side = side
      ..blank = blank
      ..lends = lends
      ..box = box;
    renderObject.parent!.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => _Sides;
}

/// The side a child of [_Sides] is, whether it is blank, whether it lends
/// its outline, and the box it lies in: null until a [_SideAt] has said.
class _SideParentData extends ContainerBoxParentData<RenderBox> {
  int? side;
  bool? blank;
  bool? lends;
  PageTurnSideBox? box;
}

/// The layers an outline is painted with ([_RenderSides._paintOutline]),
/// held from one paint to the next.
class _OutlineLayers {
  final colorFilter = LayerHandle<ColorFilterLayer>();
  final transform = LayerHandle<TransformLayer>();

  /// Lets go of both layers.
  void release() {
    colorFilter.layer = null;
    transform.layer = null;
  }
}

class _RenderSides extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _SideParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _SideParentData> {
  _RenderSides({
    required _Turn? turn,
    required this.progress,
    required PageTurnEdge edge,
    required PageTurnStyle style,
    required _SidesSemantics semantics,
    required this.describe,
    required this.onLostSize,
    required double devicePixelRatio,
  }) : _turn = turn,
       _edge = edge,
       _style = style,
       _shadowBlurs = PageTurnShadowBlurs.of(style),
       _semantics = semantics,
       _devicePixelRatio = devicePixelRatio;

  final Animation<double> progress;

  String Function(int side) describe;

  VoidCallback onLostSize;

  _Turn? _turn;

  set turn(_Turn? value) {
    if (identical(value, _turn)) return;
    _turn = value;
    _dropPictures();
    _pictureFailed = false;
    markNeedsPaint();
  }

  /// The edge the view's sheets turn over: an outline is a side mirrored
  /// over it, and a screen reader's scroll actions run across it.
  PageTurnEdge _edge;

  set edge(PageTurnEdge value) {
    if (value == _edge) return;
    _edge = value;
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  PageTurnStyle _style;

  /// The heights the turning sheet's shadow is blurred at in the style and
  /// the paints it is drawn with, got with the style and kept while they are
  /// for it, so that a turn does not make the heights and their blurs unless
  /// the style's blur radius or shadow colour changes during it.
  PageTurnShadowBlurs _shadowBlurs;

  set style(PageTurnStyle value) {
    if (value == _style) return;
    if (_picturesHoldPaper && value.backgroundColor != _style.backgroundColor) {
      _dropPictures();
    }
    _style = value;
    if (!_shadowBlurs.isFor(value)) {
      _shadowBlurs = PageTurnShadowBlurs.of(value);
    }
    markNeedsPaint();
  }

  _SidesSemantics _semantics;

  set semantics(_SidesSemantics value) {
    if (value == _semantics) return;
    _semantics = value;
    markNeedsSemanticsUpdate();
  }

  // The view's sides are a screen reader's list of them, at the position
  // shown, as a scrolling view's items are.
  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    final (:index, :page, :lastPage, :itemCount, :toStart, :toEnd) = _semantics;
    config
      ..isSemanticBoundary = true
      ..scrollPosition = page.toDouble()
      ..scrollExtentMin = 0
      ..scrollExtentMax = lastPage.toDouble()
      ..scrollChildCount = itemCount
      ..scrollIndex = index;
    if (_edge.isVerticalAxis) {
      if (toStart != null) config.onScrollUp = toStart;
      if (toEnd != null) config.onScrollDown = toEnd;
    } else {
      if (toStart != null) config.onScrollLeft = toStart;
      if (toEnd != null) config.onScrollRight = toEnd;
    }
  }

  /// The pictures the turning sheet is drawn from, of its face and of its
  /// back, but for a plain back of a sheet turning alone, which the painter
  /// draws from the face's: taken together, at the view's size and the
  /// screen's pixel ratio, when the sheet is next painted without them.
  ui.Image? _facePicture, _backPicture;

  /// Whether the pictures hold plain paper, as plain paper or an outline,
  /// which is in the style's background colour.
  bool _picturesHoldPaper = false;

  /// The screen's pixel ratio, at which the pictures are taken.
  double _devicePixelRatio;

  set devicePixelRatio(double value) {
    if (value == _devicePixelRatio) return;
    _devicePixelRatio = value;
    _dropPictures();
    markNeedsPaint();
  }

  /// Whether a picture of the turn's sheet failed to be taken, which leaves
  /// the sheet undrawn and is reported once for the turn.
  bool _pictureFailed = false;

  void _dropPictures() {
    _facePicture?.dispose();
    _backPicture?.dispose();
    _facePicture = _backPicture = null;
    _picturesHoldPaper = false;
  }

  /// The layers of the outlines last painted where their plain sides lie, by
  /// the side lending each, for the next paint to reuse. A paint lets go of
  /// those it does not paint again: of a side that has stopped lending its
  /// outline or whose sheet turns, and of one taken out of the view, whose
  /// removal lays the view out and so paints it.
  var _outlines = <RenderBox, _OutlineLayers>{};

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _SideParentData) {
      child.parentData = _SideParentData();
    }
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    progress.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    progress.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void dispose() {
    _dropPictures();
    for (final layers in _outlines.values) {
      layers.release();
    }
    _outlines.clear();
    super.dispose();
  }

  // The boundary keeps the view's repaints, one for each change of a turn's
  // progress, from repainting what is around it.
  @override
  bool get isRepaintBoundary => true;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) => null;

  @override
  void performResize() {
    assert(() {
      if (constraints.hasBoundedWidth && constraints.hasBoundedHeight) {
        return true;
      }
      throw FlutterError.fromParts([
        ErrorSummary('A PageTurnView was given unbounded constraints.'),
        ErrorDescription(
          'A PageTurnView fills the space it is given and has no size of its '
          'own, so it needs a bounded width and height. It was given '
          '$constraints.',
        ),
        ErrorHint(
          'Give it a size, for example with a SizedBox, or with an Expanded '
          'inside a Row or Column.',
        ),
      ]);
    }());
    final was = hasSize ? size : null;
    super.performResize();
    if (size == was) return;
    _dropPictures();
    if (size.isEmpty && was != null && !was.isEmpty) onLostSize();
  }

  @override
  void performLayout() {
    for (var side = firstChild; side != null; side = childAfter(side)) {
      final parentData = side.parentData! as _SideParentData;
      final box = parentData.box!.inView(size);
      side.layout(BoxConstraints.tight(box.size));
      parentData.offset = box.topLeft;
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  // A side the turning sheet carries is not painted where it lies: the sheet
  // is drawn from its picture. Nor is one that lends its outline.
  @override
  bool paintsChild(RenderBox child) {
    final parentData = child.parentData! as _SideParentData;
    final sheet = _turn?.sheet;
    return !parentData.lends! &&
        parentData.side != sheet?.face &&
        parentData.side != sheet?.back;
  }

  // A screen reader is told nothing of a side that lends its outline.
  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    for (var side = firstChild; side != null; side = childAfter(side)) {
      if (!(side.parentData! as _SideParentData).lends!) visitor(side);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final turn = _turn;
    final lastOutlines = _outlines;
    _outlines = {};
    RenderBox? face, back;
    for (var side = firstChild; side != null; side = childAfter(side)) {
      final parentData = side.parentData! as _SideParentData;
      if (parentData.lends!) {
        // A side lending its outline to a turning side is pictured for it.
        final other = otherSideOf(parentData.side!);
        if (other != turn?.sheet.face && other != turn?.sheet.back) {
          _paintOutline(
            context,
            side,
            offset + parentData.offset,
            layers: _outlines[side] =
                lastOutlines.remove(side) ?? _OutlineLayers(),
          );
        }
      } else if (parentData.side == turn?.sheet.face) {
        face = side;
      } else if (parentData.side == turn?.sheet.back) {
        back = side;
      } else {
        context.paintChild(side, offset + parentData.offset);
      }
    }
    for (final layers in lastOutlines.values) {
      layers.release();
    }
    if (turn == null) return;
    // A sheet with no size has nothing to draw.
    if (_pictureFailed || face!.size.isEmpty) return;
    if (_facePicture == null) {
      _takePictures(context, turn.sheet, face, back);
      if (_pictureFailed) return;
    }
    final facePicture = _facePicture!;
    final plain = _isPlain(face);
    final sheet = turn.sheet;
    final drag = turn.drag;
    final origin = offset + (face.parentData! as _SideParentData).offset;
    context.canvas
      ..save()
      ..translate(origin.dx, origin.dy);
    PageTurnPainter(
      image: facePicture,
      backImage: _backPicture ?? (plain ? facePicture : null),
      progress: progress.value,
      direction: sheet.direction,
      edge: sheet.edge,
      completionAngle: sheet.completionAngle,
      fingerStart: drag?.fingerStart ?? PageTurnInputs.standardFingerStart,
      fingerAcross: drag?.fingerAcross ?? PageTurnInputs.standardFingerAcross,
      leanAngle: turn.leanAngleAt(progress.value),
      style: _style,
      shadowBlurs: _shadowBlurs,
    ).paint(context.canvas, face.size);
    context.canvas.restore();
  }

  /// Whether [side] is plain paper.
  bool _isPlain(RenderBox side) => (side.parentData! as _SideParentData).blank!;

  /// Takes the pictures [sheet] is drawn from as it turns, of [face], the box
  /// of its face, and of its back, whose box is [back]: none where the content
  /// does not have it, as in the single layout without a back builder.
  void _takePictures(
    PaintingContext context,
    PageTurnSheet sheet,
    RenderBox face,
    RenderBox? back,
  ) {
    // The sides that are not plain, by side: what a plain side takes the
    // outline of.
    final pictured = {
      for (var side = firstChild; side != null; side = childAfter(side))
        if (!_isPlain(side)) (side.parentData! as _SideParentData).side!: side,
    };
    // A picture of the turning side [side], whose box is [box]: of the side
    // itself, or where it is plain, of the outline of its sheet's other side,
    // or of plain paper where that side is plain too.
    ui.Image? pictureOf(int side, RenderBox? box) {
      if (box != null && !_isPlain(box)) {
        return _pictureOf(
          context,
          side,
          box.size,
          (context, offset) => context.paintChild(box, offset),
        );
      }
      _picturesHoldPaper = true;
      final other = pictured[otherSideOf(side)];
      return other != null
          ? _pictureOf(
              context,
              side,
              other.size,
              (context, offset) => _paintOutline(context, other, offset),
            )
          : _pictureOf(
              context,
              side,
              face.size,
              (context, offset) => _paintPaper(context, offset & face.size),
            );
    }

    // The back's picture is taken only where the face's was. A plain back of
    // a sheet turning alone takes the face's outline in the painter, and if
    // the face is plain too, the face's picture of plain paper.
    _facePicture = pictureOf(sheet.face, face);
    final turnsAlone = otherSideOf(sheet.face) == sheet.back;
    final backPlain = back == null || _isPlain(back);
    if (_facePicture != null && !(turnsAlone && backPlain)) {
      _backPicture = pictureOf(sheet.back, back);
    }
  }

  /// Paints [rect] in plain paper.
  void _paintPaper(PaintingContext context, Rect rect) =>
      context.canvas.drawRect(rect, Paint()..color = _style.backgroundColor);

  /// Paints the outline of [side] at [offset], as plain paper on the other
  /// side of [side]'s sheet has it: [side] mirrored over the edge the sheets
  /// turn over, in the colour of plain paper wherever it paints. A side that
  /// holds a platform view, which cannot be drawn so, gives all of its box.
  /// With [layers], the outline is painted with the layers they hold, which
  /// then hold those it was painted with.
  void _paintOutline(
    PaintingContext context,
    RenderBox side,
    Offset offset, {
    _OutlineLayers? layers,
  }) {
    final mirror = _edge.isVerticalAxis
        ? (Matrix4.diagonal3Values(1, -1, 1)
            ..setTranslationRaw(0, side.size.height, 0))
        : (Matrix4.diagonal3Values(-1, 1, 1)
            ..setTranslationRaw(side.size.width, 0, 0));
    final layer = context.pushColorFilter(
      offset,
      ColorFilter.mode(_style.backgroundColor, BlendMode.srcIn),
      (context, offset) {
        final transform = context.pushTransform(
          true,
          offset,
          mirror,
          (context, offset) => context.paintChild(side, offset),
          oldLayer: layers?.transform.layer,
        );
        layers?.transform.layer = transform;
      },
      oldLayer: layers?.colorFilter.layer,
    );
    layers?.colorFilter.layer = layer;
    if (layer.supportsRasterization()) return;
    layer.remove();
    layers?.release();
    _paintPaper(context, offset & side.size);
  }

  /// A picture, of [size], of what [paint] paints for the turning side
  /// [side], taken without drawing it in the view, or null where it cannot be
  /// taken: then the failure is reported, and the sheet goes undrawn for the
  /// rest of the turn.
  ui.Image? _pictureOf(
    PaintingContext context,
    int side,
    Size size,
    PaintingContextCallback paint,
  ) {
    final name = describe(side);
    // The picture is taken while the layer is in the layer tree: what
    // follows a layer link on the side is placed by it only while both are.
    final layer = OffsetLayer();
    try {
      context.pushLayer(layer, paint, Offset.zero);
      if (!layer.supportsRasterization()) {
        throw FlutterError(
          '${name[0].toUpperCase()}${name.substring(1)} of a PageTurnView '
          'holds a platform view, which cannot be made into the picture a '
          'turning sheet is drawn from.',
        );
      }
      return layer.toImageSync(
        Offset.zero & size,
        pixelRatio: _devicePixelRatio,
      );
    } catch (error, stack) {
      _pictureFailed = true;
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'page_turn_animation',
          context: ErrorDescription(
            'while taking the picture of $name of a PageTurnView for a '
            'turning sheet',
          ),
        ),
      );
      return null;
    } finally {
      layer.remove();
    }
  }
}

import 'dart:async';
import 'dart:math' as math;

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/ui/widgets/keyboard_control.dart';
import 'package:masiro/ui/widgets/nav_bar.dart';

/// 页面自己的按键处理；返回 true 表示已处理，不再走通用导航。
typedef PageKeyHandler = bool Function(KeyEvent event);

const List<LogicalKeyboardKey> _tabKeys = [
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
];

/// 一次方向键最多带动的滚动量（视口高度的倍数），留一点重叠方便衔接。
const double _arrowStep = 0.8;
const double _pageStep = 0.9;

/// 全局键盘导航，放在应用最外层，对所有页面和弹窗生效：
///
/// - 方向键：移动焦点；那个方向暂时没有控件就滚动页面。
/// - Enter / 空格：点击当前控件（Flutter 自带）；菜单键 / Shift+F10：长按。
/// - PageUp / PageDown / Home / End：翻屏、到顶、到底。
/// - Esc / Alt+←：返回；F5：刷新。
/// - F6：在导航列表与内容之间切换；Ctrl+数字：直接切到第几个分页。
///
/// Flutter 自带的方向键导航只在当前路由内找控件（到不了导航栏）、
/// 不会滚动没有控件的内容，滑块和输入框还会困住焦点，所以这里自己实现。
class KeyboardNavigation extends StatefulWidget {
  const KeyboardNavigation({
    super.key,
    required this.onBack,
    this.onSelectTab,
    this.currentTab,
    required this.child,
  });

  final VoidCallback onBack;

  /// 切到导航列表的第几项（从 0 开始）；只在导航列表露出来时调用。
  final ValueChanged<int>? onSelectTab;

  /// 导航列表当前选中的下标。
  final int Function()? currentTab;
  final Widget child;

  static final List<PageKeyHandler> _pageHandlers = <PageKeyHandler>[];

  static void addPageHandler(PageKeyHandler handler) =>
      _pageHandlers.add(handler);

  static void removePageHandler(PageKeyHandler handler) =>
      _pageHandlers.remove(handler);

  /// 焦点是否在某个可操作的控件上。
  static bool get hasFocusedControl {
    final focus = FocusManager.instance.primaryFocus;
    return focus != null && _isTarget(focus);
  }

  /// 把焦点放到 [T] 里的第一个控件（最上、最左）。
  static void focusFirstIn<T extends Widget>() {
    final nodes = _targets()
        .where((node) => node.context!.findAncestorWidgetOfExactType<T>() != null)
        .toList()
      ..sort(_byPosition);
    nodes.firstOrNull?.requestFocus();
  }

  @override
  State<KeyboardNavigation> createState() => _KeyboardNavigationState();
}

class _KeyboardNavigationState extends State<KeyboardNavigation> {
  /// 焦点框的位置，null 表示不显示。
  final _ring = ValueNotifier<Rect?>(null);

  /// 最近一次操作是否来自键盘；触摸和鼠标操作时不显示焦点框。
  bool _usingKeyboard = false;
  bool _tracking = false;

  /// 进入导航列表之前的焦点，F6 切回时恢复。
  FocusNode? _beforeNavList;

  /// 已经尝试过加载更多的列表长度：没有新内容时不反复触发。
  final Expando<double> _loadedExtents = Expando<double>();

  @override
  void initState() {
    super.initState();
    FocusManager.instance
      ..addEarlyKeyEventHandler(_onKey)
      ..addListener(_trackRing);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    FocusManager.instance
      ..removeEarlyKeyEventHandler(_onKey)
      ..removeListener(_trackRing);
    _ring.dispose();
    super.dispose();
  }

  void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent) {
      _usingKeyboard = false;
      _ring.value = null;
    }
  }

  // ---- 按键 ----

  KeyEventResult _onKey(KeyEvent event) {
    if (event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    for (final handler in KeyboardNavigation._pageHandlers.reversed.toList()) {
      if (handler(event)) {
        return KeyEventResult.handled;
      }
    }
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    final focus = FocusManager.instance.primaryFocus;
    final focusContext = focus?.context;

    if (keyboard.isAltPressed && key == LogicalKeyboardKey.arrowLeft) {
      if (event is KeyDownEvent) {
        widget.onBack();
      }
      return KeyEventResult.handled;
    }
    if (keyboard.isControlPressed && !keyboard.isAltPressed) {
      final tab = _tabKeys.indexOf(key);
      if (tab >= 0 && _navListNodes().length > tab) {
        if (event is KeyDownEvent) {
          widget.onSelectTab?.call(tab);
        }
        return KeyEventResult.handled;
      }
    }
    if (keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.f6) {
      return event is KeyRepeatEvent || _toggleNavList()
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }

    final editable =
        focusContext?.findAncestorStateOfType<EditableTextState>();
    if (editable != null) {
      return _onTextFieldKey(focus!, editable, event);
    }
    if (key == LogicalKeyboardKey.escape) {
      if (event is KeyDownEvent) {
        widget.onBack();
      }
      return KeyEventResult.handled;
    }
    if (focusContext?.findAncestorWidgetOfExactType<KeyboardPassthrough>() !=
        null) {
      return KeyEventResult.skipRemainingHandlers;
    }
    if (key == LogicalKeyboardKey.tab ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.space) {
      _useKeyboard();
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.contextMenu ||
        (keyboard.isShiftPressed && key == LogicalKeyboardKey.f10)) {
      return _longPress(focusContext)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    if (keyboard.isShiftPressed) {
      return KeyEventResult.ignored; // Shift+方向键是选字。
    }
    if (key == LogicalKeyboardKey.f5) {
      _refresh();
      return KeyEventResult.handled;
    }

    final direction = switch (key) {
      LogicalKeyboardKey.arrowUp => TraversalDirection.up,
      LogicalKeyboardKey.arrowDown => TraversalDirection.down,
      LogicalKeyboardKey.arrowLeft => TraversalDirection.left,
      LogicalKeyboardKey.arrowRight => TraversalDirection.right,
      _ => null,
    };
    if (direction != null) {
      return _onArrow(direction, focusContext);
    }

    final scrollable = _currentScrollable();
    if (scrollable == null) {
      return KeyEventResult.ignored;
    }
    switch (key) {
      case LogicalKeyboardKey.pageDown:
      case LogicalKeyboardKey.navigateNext:
        _scroll(scrollable, forward: true, step: _pageStep);
      case LogicalKeyboardKey.pageUp:
      case LogicalKeyboardKey.navigatePrevious:
        _scroll(scrollable, forward: false, step: _pageStep);
      case LogicalKeyboardKey.home:
        scrollable.position.jumpTo(scrollable.position.minScrollExtent);
      case LogicalKeyboardKey.end:
        scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
      default:
        return KeyEventResult.ignored;
    }
    _useKeyboard();
    return KeyEventResult.handled;
  }

  /// 输入框里方向键移动光标；单行的上下键、多行到头之后才离开输入框。
  KeyEventResult _onTextFieldKey(
    FocusNode focus,
    EditableTextState editable,
    KeyEvent event,
  ) {
    final value = editable.textEditingValue;
    final key = event.logicalKey;
    // 输入法正在组字：按键都属于输入法。
    if (value.composing.isValid && !value.composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.escape) {
      focus.unfocus();
      return KeyEventResult.handled;
    }
    if (HardwareKeyboard.instance.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    final singleLine = editable.widget.maxLines == 1;
    final selection = value.selection;
    if (key == LogicalKeyboardKey.arrowUp &&
        (singleLine || selection.extentOffset <= 0)) {
      _move(TraversalDirection.up);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown &&
        (singleLine || selection.extentOffset >= value.text.length)) {
      _move(TraversalDirection.down);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _onArrow(
    TraversalDirection direction,
    BuildContext? focusContext,
  ) {
    final axis = _axisOf(direction);
    // 滑块：左右调整数值，上下离开。
    if (axis == Axis.horizontal &&
        focusContext?.findAncestorWidgetOfExactType<Slider>() != null) {
      _useKeyboard();
      return KeyEventResult.ignored;
    }
    final control =
        focusContext?.findAncestorWidgetOfExactType<KeyboardControl>();
    if (control != null &&
        control.axis == axis &&
        (control.onAdjust?.call(_isForward(direction)) ?? false)) {
      _useKeyboard();
      return KeyEventResult.handled;
    }
    _move(direction);
    return KeyEventResult.handled;
  }

  /// 导航列表里露出来的各项，按显示顺序；被其它页面盖住时为空。
  List<FocusNode> _navListNodes() => _targets()
      .where(
        (node) =>
            _isInNavList(node) &&
            // 列表上方的头像不算。
            (node.context!.findAncestorWidgetOfExactType<NavigationRail>() !=
                    null ||
                node.context!.findAncestorWidgetOfExactType<NavigationBar>() !=
                    null) &&
            _isVisible(node),
      )
      .toList()
    ..sort(_byPosition);

  bool _isInNavList(FocusNode node) =>
      node.context!.findAncestorWidgetOfExactType<NavBar>() != null;

  bool _toggleNavList() {
    final items = _navListNodes();
    if (items.isEmpty) {
      return false;
    }
    _useKeyboard();
    final focus = FocusManager.instance.primaryFocus;
    final current = focus != null && _isTarget(focus) ? focus : null;
    if (current == null || !_isInNavList(current)) {
      _beforeNavList = current;
      final tab = widget.currentTab?.call() ?? 0;
      items[tab.clamp(0, items.length - 1)].requestFocus();
      return true;
    }
    final before = _beforeNavList;
    _beforeNavList = null;
    if (before != null && _isTarget(before) && _isVisible(before)) {
      before.requestFocus();
      return true;
    }
    final content = _targets().where((node) => !_isInNavList(node)).toList()
      ..sort(_byPosition);
    content.where(_isVisible).firstOrNull?.requestFocus();
    return true;
  }

  bool _longPress(BuildContext? context) {
    VoidCallback? action;
    context?.visitAncestorElements((element) {
      final widget = element.widget;
      if (widget is InkResponse) {
        action = widget.onLongPress;
        return false;
      }
      return true;
    });
    action?.call();
    return action != null;
  }

  // ---- 移动焦点 ----

  void _move(TraversalDirection direction) {
    _useKeyboard();
    final focus = FocusManager.instance.primaryFocus;
    final current = focus != null && _isTarget(focus) ? focus : null;
    if (_axisOf(direction) == Axis.vertical) {
      _moveVertically(current, direction);
    } else {
      _moveHorizontally(current, direction);
    }
  }

  void _moveVertically(FocusNode? current, TraversalDirection direction) {
    final forward = _isForward(direction);
    final scrollable = _currentScrollable();
    final viewport = scrollable == null ? null : _rectOf(scrollable.context);
    if (scrollable == null || viewport == null) {
      _focusOutside(current, direction);
      return;
    }
    final inside = _targets()
        .where((node) => node != current && _isInside(node, scrollable))
        .toList();
    // 焦点已经滚出画面（或还没有焦点）时，从画面边缘开始找。
    final focusVisible = current != null && current.rect.overlaps(viewport);
    final origin = focusVisible
        ? current.rect
        : Rect.fromLTWH(
            viewport.left,
            forward ? viewport.top - 1 : viewport.bottom + 1,
            viewport.width,
            0,
          );
    final canScroll = _canScroll(scrollable, forward: forward);
    final next = _closest(
      inside,
      origin,
      direction,
      accept: (node) => !node.rect.overlaps(viewport) || _isVisible(node),
    );
    if (next != null) {
      final rect = next.rect;
      final distance = forward
          ? math.min(rect.bottom - viewport.bottom, rect.top - viewport.top)
          : math.min(viewport.top - rect.top, viewport.bottom - rect.bottom);
      // 太远说明中间还有没看到的内容，先滚动一段。
      if (!canScroll || distance <= viewport.height * _arrowStep) {
        _focus(next, forward: forward);
        return;
      }
    }
    if (canScroll) {
      _scroll(scrollable, forward: forward, step: _arrowStep);
      return;
    }
    if (forward && _loadMore(scrollable)) {
      return;
    }
    _focusOutside(current, direction);
  }

  void _moveHorizontally(FocusNode? current, TraversalDirection direction) {
    final row =
        current == null ? null : _scrollableOf(current.context!, Axis.horizontal);
    if (current == null || row == null) {
      _focusOutside(current, direction);
      return;
    }
    // 横向列表里允许选中画面外的项。
    final next = _closest(
      _targets().where((node) => node != current),
      current.rect,
      direction,
      accept: (node) => _isInside(node, row) || _isVisible(node),
    );
    if (next != null) {
      _focus(next, forward: _isForward(direction));
    }
  }

  void _focusOutside(FocusNode? current, TraversalDirection direction) {
    final forward = _isForward(direction);
    final nodes = _targets().where((node) => node != current).toList();
    if (current == null) {
      nodes.sort(_byPosition);
      final first = nodes.where(_isVisible).firstOrNull;
      if (first != null) {
        _focus(first, forward: forward);
      }
      return;
    }
    final next = _closest(nodes, current.rect, direction, accept: _isVisible);
    if (next != null) {
      _focus(next, forward: forward);
    }
  }

  void _focus(FocusNode node, {required bool forward}) {
    node.requestFocus();
    unawaited(
      Scrollable.ensureVisible(
        node.context!,
        duration: motionDuration(context, const Duration(milliseconds: 120)),
        alignmentPolicy: forward
            ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
            : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ),
    );
  }

  FocusNode? _closest(
    Iterable<FocusNode> nodes,
    Rect origin,
    TraversalDirection direction, {
    required bool Function(FocusNode node) accept,
  }) {
    final scored = <(double, FocusNode)>[];
    for (final node in nodes) {
      final score = focusDistance(origin, node.rect, direction);
      if (score != null) {
        scored.add((score, node));
      }
    }
    scored.sort((a, b) => a.$1.compareTo(b.$1));
    // 是否看得见要做命中测试，按距离逐个检查，找到就停。
    for (final (_, node) in scored) {
      if (accept(node)) {
        return node;
      }
    }
    return null;
  }

  /// 是否真的露在外面：被弹窗盖住、透明隐藏或滑出屏幕的都不算。
  bool _isVisible(FocusNode node) {
    final target = node.context?.findRenderObject();
    var rect = node.rect.intersect(Offset.zero & MediaQuery.sizeOf(context));
    for (final axis in Axis.values) {
      final scrollable = _scrollableOf(node.context!, axis);
      final viewport = scrollable == null ? null : _rectOf(scrollable.context);
      if (viewport != null) {
        rect = rect.intersect(viewport);
      }
    }
    if (target == null || rect.width <= 0 || rect.height <= 0) {
      return false;
    }
    return _hits(target, rect.center);
  }

  bool _hits(RenderObject target, Offset position) {
    final result = HitTestResult();
    WidgetsBinding.instance
        .hitTestInView(result, position, View.of(context).viewId);
    for (final entry in result.path) {
      Object? object = entry.target;
      while (object is RenderObject) {
        if (identical(object, target)) {
          return true;
        }
        object = object.parent;
      }
    }
    return false;
  }

  // ---- 滚动 ----

  /// 当前焦点所在的竖向列表；没有焦点时取画面上最大的一个。
  ScrollableState? _currentScrollable() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus != null && _isTarget(focus)) {
      final own = _scrollableOf(focus.context!, Axis.vertical);
      if (own != null) {
        return own;
      }
    }
    if (focus != null && _isTarget(focus)) {
      return null;
    }
    ScrollableState? largest;
    var largestArea = 0.0;
    void visit(Element element) {
      if (element is StatefulElement && element.state is ScrollableState) {
        final state = element.state as ScrollableState;
        final rect = _rectOf(element);
        if (state.position.axis == Axis.vertical &&
            rect != null &&
            element.findAncestorStateOfType<EditableTextState>() == null &&
            _hits(element.renderObject!, rect.center)) {
          final area = rect.width * rect.height;
          if (area > largestArea) {
            largest = state;
            largestArea = area;
          }
        }
      }
      element.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
    return largest;
  }

  bool _canScroll(ScrollableState scrollable, {required bool forward}) {
    bool more(ScrollMetrics metrics) =>
        (forward ? metrics.extentAfter : metrics.extentBefore) > 0.5;
    if (more(scrollable.position)) {
      return true;
    }
    final outer = scrollable.context
        .findAncestorStateOfType<NestedScrollViewState>()
        ?.outerController;
    return outer != null && outer.hasClients && more(outer.position);
  }

  void _scroll(
    ScrollableState scrollable, {
    required bool forward,
    required double step,
  }) {
    final position = scrollable.position;
    final delta = position.viewportDimension * (forward ? step : -step);
    final nested =
        scrollable.context.findAncestorStateOfType<NestedScrollViewState>() !=
            null;
    if (nested) {
      position.pointerScroll(delta); // 内外两层由它自己分配。
      return;
    }
    final target = (position.pixels + delta)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    if (reduceMotionOf(context)) {
      position.jumpTo(target);
    } else {
      unawaited(
        position.animateTo(
          target,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  /// 列表到底后再按一次下：加载下一页。返回是否触发。
  bool _loadMore(ScrollableState scrollable) {
    final refresh =
        scrollable.context.findAncestorWidgetOfExactType<EasyRefresh>();
    final onLoad = refresh?.onLoad;
    final position = scrollable.position;
    if (onLoad == null ||
        _loadedExtents[position] == position.maxScrollExtent) {
      return false;
    }
    _loadedExtents[position] = position.maxScrollExtent;
    final controller = refresh!.controller;
    if (controller != null) {
      unawaited(controller.callLoad());
    } else {
      onLoad();
    }
    return true;
  }

  void _refresh() {
    final scrollable = _currentScrollable();
    if (scrollable == null) {
      return;
    }
    _loadedExtents[scrollable.position] = null;
    final indicator =
        scrollable.context.findAncestorStateOfType<RefreshIndicatorState>();
    if (indicator != null) {
      unawaited(indicator.show());
      return;
    }
    final refresh =
        scrollable.context.findAncestorWidgetOfExactType<EasyRefresh>();
    final controller = refresh?.controller;
    if (refresh?.onRefresh == null) {
      return;
    }
    if (controller != null) {
      unawaited(controller.callRefresh());
    } else {
      refresh!.onRefresh!();
    }
  }

  // ---- 焦点框 ----

  void _useKeyboard() {
    _usingKeyboard = true;
    _trackRing();
  }

  /// 显示期间每一帧校正位置，跟上滚动和转场；画面静止时不产生新的帧。
  void _trackRing() {
    if (_tracking || !_usingKeyboard) {
      return;
    }
    _tracking = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _tracking = false;
        if (!mounted || !_usingKeyboard) {
          return;
        }
        _ring.value = _ringRect();
        if (_ring.value != null) {
          _tracking = true;
          WidgetsBinding.instance.addPostFrameCallback(_followRing);
        }
      })
      ..ensureVisualUpdate();
  }

  void _followRing(Duration _) {
    _tracking = false;
    if (!mounted || !_usingKeyboard) {
      return;
    }
    _ring.value = _ringRect();
    if (_ring.value != null) {
      _tracking = true;
      WidgetsBinding.instance.addPostFrameCallback(_followRing);
    }
  }

  Rect? _ringRect() {
    final focus = FocusManager.instance.primaryFocus;
    final focusContext = focus?.context;
    if (focus == null ||
        focusContext == null ||
        !_isTarget(focus) ||
        focusContext.findAncestorStateOfType<EditableTextState>() != null ||
        focusContext.findAncestorWidgetOfExactType<KeyboardPassthrough>() !=
            null) {
      return null; // 输入框有自己的样式。
    }
    var rect = focus.rect;
    for (final axis in Axis.values) {
      final scrollable = _scrollableOf(focusContext, axis);
      final viewport = scrollable == null ? null : _rectOf(scrollable.context);
      if (viewport != null) {
        rect = rect.intersect(viewport);
      }
    }
    return rect.width <= 0 || rect.height <= 0 ? null : rect;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      foregroundPainter: _FocusRingPainter(
        _ring,
        color: scheme.primary,
        outline: scheme.surface,
      ),
      child: widget.child,
    );
  }
}

class _FocusRingPainter extends CustomPainter {
  _FocusRingPainter(this.rect, {required this.color, required this.outline})
      : super(repaint: rect);

  final ValueNotifier<Rect?> rect;
  final Color color;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    final target = rect.value?.intersect(Offset.zero & size);
    if (target == null || target.width <= 0 || target.height <= 0) {
      return;
    }
    final shape = RRect.fromRectAndRadius(
      target.deflate(1.5),
      const Radius.circular(8),
    );
    // 先描一圈底色，压在封面等图片上也看得清。
    for (final (width, color) in [(5.0, outline), (2.5, this.color)]) {
      canvas.drawRRect(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_FocusRingPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.outline != outline;
}

// ---- 工具 ----

Axis _axisOf(TraversalDirection direction) =>
    direction == TraversalDirection.up || direction == TraversalDirection.down
        ? Axis.vertical
        : Axis.horizontal;

bool _isForward(TraversalDirection direction) =>
    direction == TraversalDirection.down ||
    direction == TraversalDirection.right;

/// 从 [from] 往 [direction] 到 [to] 的距离；不在那个方向时返回 null。
///
/// 侧向错开的代价更高，优先走同一列/同一行。
@visibleForTesting
double? focusDistance(Rect from, Rect to, TraversalDirection direction) {
  // 统一转成「往下」来算。
  Rect turn(Rect rect) => switch (direction) {
        TraversalDirection.down => rect,
        TraversalDirection.up =>
          Rect.fromLTRB(rect.left, -rect.bottom, rect.right, -rect.top),
        TraversalDirection.right =>
          Rect.fromLTRB(rect.top, rect.left, rect.bottom, rect.right),
        TraversalDirection.left =>
          Rect.fromLTRB(rect.top, -rect.right, rect.bottom, -rect.left),
      };
  final a = turn(from);
  final b = turn(to);
  final ahead = b.center.dy - a.center.dy;
  if (ahead <= math.max(1, math.min(a.height, b.height) * 0.25)) {
    return null;
  }
  final gap = math.max(0.0, b.top - a.bottom);
  final aside = math.max(0.0, math.max(b.left - a.right, a.left - b.right));
  return gap + aside * 3 + ahead * 0.1 + (b.left - a.left).abs() * 0.05;
}

Iterable<FocusNode> _targets() =>
    FocusManager.instance.rootScope.descendants.where(_isTarget);

bool _isTarget(FocusNode node) {
  final context = node.context;
  if (node is FocusScopeNode ||
      context == null ||
      !context.mounted ||
      !node.canRequestFocus ||
      node.skipTraversal) {
    return false;
  }
  final box = context.findRenderObject();
  return box is RenderBox &&
      box.attached &&
      box.hasSize &&
      !box.size.isEmpty &&
      // 得到过焦点的列表项滚出画面后仍会保留，但没有有效位置。
      node.rect.isFinite &&
      !_isSelectionRegion(context);
}

/// 可选字区域整块是一个焦点，不是可操作的控件。
bool _isSelectionRegion(BuildContext context) {
  var result = false;
  context.visitAncestorElements((element) {
    result = element.widget is SelectableRegion;
    return !result && element.widget is! Focus;
  });
  return result;
}

int _byPosition(FocusNode a, FocusNode b) {
  final vertical = a.rect.top.compareTo(b.rect.top);
  return vertical != 0 ? vertical : a.rect.left.compareTo(b.rect.left);
}

ScrollableState? _scrollableOf(BuildContext context, Axis axis) {
  var state = context.findAncestorStateOfType<ScrollableState>();
  while (state != null && state.position.axis != axis) {
    state = state.context.findAncestorStateOfType<ScrollableState>();
  }
  return state;
}

bool _isInside(FocusNode node, ScrollableState scrollable) {
  var state = node.context!.findAncestorStateOfType<ScrollableState>();
  while (state != null && state != scrollable) {
    state = state.context.findAncestorStateOfType<ScrollableState>();
  }
  return state != null;
}

Rect? _rectOf(BuildContext context) {
  final box = context.findRenderObject();
  return box is RenderBox && box.attached && box.hasSize
      ? MatrixUtils.transformRect(
          box.getTransformTo(null),
          Offset.zero & box.size,
        )
      : null;
}

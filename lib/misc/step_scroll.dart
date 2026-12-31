import 'dart:async';

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:masiro/misc/line_step.dart';
import 'package:masiro/misc/motion.dart';

/// 不超过这个比例的控件整块翻动，更高的拆开按里面的内容找断点。
const double _atomicRatio = 0.6;

/// 一次至少翻这么多，避免断点太近时几乎没动。
const double _minStepRatio = 0.35;

/// 找不到合适断点时翻动的比例，留一点重叠方便衔接。
const double _fallbackRatio = 0.9;

/// 让 EasyRefresh 里的列表也支持 [StepScrollBehavior]；应用启动时调用一次。
void installStepScrollForEasyRefresh() {
  EasyRefresh.defaultScrollBehaviorBuilder =
      (physics) => _StepRefreshScrollBehavior(physics);
}

/// 无动画模式下，普通页面的竖向列表不再跟手滚动：
/// 滑动一次直接翻一屏，落点对齐到控件边缘。
///
/// 没开无动画模式时与默认行为完全一致。
class StepScrollBehavior extends MaterialScrollBehavior {
  const StepScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      _stepPhysics(context, super.getScrollPhysics(context));

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) =>
      // 无动画模式下到头就停住，不要拉伸或发光。
      _wrapRegion(
        context,
        reduceMotionOf(context)
            ? child
            : super.buildOverscrollIndicator(context, child, details),
      );
}

/// 无动画模式下趁停住时先把下一屏建好，翻屏那一帧就不用现建一整屏控件。
///
/// 翻动时先收回预建范围，否则那一帧还要再多建一屏；停稳后再重新预建。
class StepPrebuild extends StatefulWidget {
  const StepPrebuild({super.key, required this.builder});

  /// `cacheExtent` 传给列表；`null` 表示用默认值。
  final Widget Function(BuildContext context, double? cacheExtent) builder;

  @override
  State<StepPrebuild> createState() => _StepPrebuildState();
}

class _StepPrebuildState extends State<StepPrebuild> {
  static const _settle = Duration(milliseconds: 120);

  Timer? _timer;
  bool _prebuild = false;

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(_settle, () {
      if (mounted) {
        setState(() => _prebuild = true);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    _prebuild = false;
    if (reduceMotionOf(context)) {
      _schedule();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool _onScroll(ScrollUpdateNotification notification) {
    if (notification.depth == 0 && reduceMotionOf(context)) {
      if (_prebuild &&
          SchedulerBinding.instance.schedulerPhase !=
              SchedulerPhase.persistentCallbacks) {
        setState(() => _prebuild = false);
      }
      _schedule();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollUpdateNotification>(
      onNotification: _onScroll,
      child: LayoutBuilder(
        builder: (context, constraints) => widget.builder(
          context,
          _prebuild && constraints.maxHeight.isFinite
              ? constraints.maxHeight
              : null,
        ),
      ),
    );
  }
}

/// EasyRefresh 有自己的滚动物理，只在它外面加一层翻屏。
class _StepRefreshScrollBehavior extends ERScrollBehavior {
  const _StepRefreshScrollBehavior([super.physics]);

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      _stepPhysics(context, super.getScrollPhysics(context));

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) =>
      // 无动画模式下到头就停住，不要拉伸或发光。
      _wrapRegion(
        context,
        reduceMotionOf(context)
            ? child
            : super.buildOverscrollIndicator(context, child, details),
      );
}

/// [context] 是 Scrollable 自己的 context。横向、反向列表和
/// NestedScrollView（内外两层联动）保持原来的滚动。
bool _supportsStep(BuildContext context) {
  final widget = context.widget;
  return widget is Scrollable &&
      widget.axisDirection == AxisDirection.down &&
      context.findAncestorWidgetOfExactType<NestedScrollView>() == null;
}

ScrollPhysics _stepPhysics(BuildContext context, ScrollPhysics base) =>
    _supportsStep(context) && reduceMotionOf(context)
        ? _StepScrollPhysics(parent: base)
        : base;

Widget _wrapRegion(BuildContext context, Widget child) =>
    _supportsStep(context)
        ? _StepScrollRegion(enabled: reduceMotionOf(context), child: child)
        : child;

/// 某个滚动位置的翻屏状态。
class _StepState {
  /// 本次手势累计的手指位移（向下为正）。
  double drag = 0;

  /// 往后翻之前的位置，往回翻时原路返回。
  final List<double> history = <double>[];
}

/// 只有外面套了 [_StepScrollRegion] 的滚动位置才在这里登记。
///
/// 多行输入框也会用到同一套物理，但它不显示越界效果、没有套壳；
/// 没登记就照常滚动，不会变成滑不动。
final Expando<_StepState> _stepStates = Expando<_StepState>();

/// 拖动只累计、不移动，到底后也停住不回弹；只有顶端的下拉刷新照旧。
class _StepScrollPhysics extends ScrollPhysics {
  const _StepScrollPhysics({super.parent});

  @override
  _StepScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _StepScrollPhysics(parent: buildParent(ancestor));

  /// 松手后不再惯性滑动。
  @override
  double get maxFlingVelocity => 0;

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    final state = _stepStates[position];
    final pullToRefresh = offset > 0 && position.extentBefore <= 0;
    if (state == null || position.outOfRange || pullToRefresh) {
      return super.applyPhysicsToUserOffset(position, offset);
    }
    state.drag += offset;
    return 0;
  }
}

class _StepScrollRegion extends StatelessWidget {
  const _StepScrollRegion({required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        if (notification.depth == 0) {
          _register(notification.context);
        }
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: child,
      ),
    );
  }

  void _register(BuildContext context) {
    final position = Scrollable.maybeOf(context)?.position;
    if (position != null) {
      _stepStates[position] =
          enabled ? (_stepStates[position] ?? _StepState()) : null;
    }
  }

  bool _onScroll(ScrollNotification notification) {
    if (!enabled || notification.depth != 0) {
      return false;
    }
    final context = notification.context;
    final position =
        context == null ? null : Scrollable.maybeOf(context)?.position;
    final state = position == null ? null : _stepStates[position];
    if (context == null || position == null || state == null) {
      return false;
    }
    if (notification is ScrollStartNotification) {
      state.drag = 0;
    } else if (notification is ScrollEndNotification) {
      final drag = state.drag;
      state.drag = 0;
      if (drag.abs() >= stepDragThreshold) {
        // 正在切换滚动状态，等它结束再跳。
        scheduleMicrotask(() {
          if (!context.mounted) {
            return;
          }
          if (drag < 0 && position.extentAfter <= 0) {
            _loadMore(context);
            return;
          }
          stepScrollPage(context, position, next: drag < 0);
        });
      }
    }
    return false;
  }
}

/// 已经到底时再翻：有下一页就加载，否则什么都不做。
void _loadMore(BuildContext context) {
  final refresh = context.findAncestorWidgetOfExactType<EasyRefresh>();
  final onLoad = refresh?.onLoad;
  if (onLoad == null) {
    return;
  }
  final controller = refresh!.controller;
  if (controller == null) {
    onLoad();
  } else {
    unawaited(controller.callLoad());
  }
}

/// 把 [position] 翻一屏；[context] 是 Scrollable 内部的 context。
@visibleForTesting
void stepScrollPage(
  BuildContext context,
  ScrollPosition position, {
  required bool next,
}) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.hasSize || !position.hasContentDimensions) {
    return;
  }
  final height = box.size.height;
  final history = (_stepStates[position] ??= _StepState()).history;
  final pixels = position.pixels;
  void jump(double target) => position.jumpTo(
        target.clamp(position.minScrollExtent, position.maxScrollExtent),
      );

  if (next) {
    final delta = stepScrollDelta(collectBlocks(box), height, next: true);
    // 下面没有内容了，只剩留白。
    final step = delta ?? position.extentAfter;
    if (history.isEmpty || history.last < pixels) {
      history.add(pixels);
    }
    jump(
      pixels +
          (delta != null && step < height * _minStepRatio
              ? height * _fallbackRatio
              : step),
    );
    return;
  }

  while (history.isNotEmpty && history.last >= pixels - 1) {
    history.removeLast();
  }
  if (history.isNotEmpty && pixels - history.last <= height) {
    jump(history.removeLast());
    return;
  }
  history.clear();
  final blocks = collectBlocks(box);
  final delta = stepScrollDelta(blocks, height, next: false);
  // 目标上面还有内容，才说明这一屏量完整了（列表只预建一小段）。
  if (delta != null &&
      delta <= -height * _minStepRatio &&
      blocks.first.top < delta - 1) {
    jump(pixels + delta);
    return;
  }
  // 上面的内容还没建出来：先翻过去，下一帧再对齐到控件边缘。
  jump(pixels - height * _fallbackRatio);
  if (position.extentBefore <= 0) {
    return;
  }
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted || !box.attached) {
      return;
    }
    for (final block in collectBlocks(box)) {
      if (block.top < -1 && block.bottom > 1) {
        // 露出整块；放不下就从下一块开始。
        final fits = pixels - (position.pixels + block.top) <= height;
        jump(position.pixels + (fits ? block.top : block.bottom));
        return;
      }
    }
  });
}

/// 收集视口上下各一屏内的「整块」：矮的控件整块算，高的拆成子控件或文字行。
List<LineBox> collectBlocks(RenderBox viewport) {
  final height = viewport.size.height;
  final result = <LineBox>[];
  void visit(RenderObject object) {
    if (object is RenderOffstage && object.offstage) {
      return;
    }
    if (object is RenderBox && object.hasSize && object.attached) {
      final size = object.size.height;
      if (size <= 0) {
        return;
      }
      final top = object.localToGlobal(Offset.zero, ancestor: viewport).dy;
      if (top > height * 2 || top + size < -height * 1.5) {
        return;
      }
      if (object is RenderParagraph && size > height * _atomicRatio) {
        addTextLines(object, top, result);
        return;
      }
      var isLeaf = true;
      object.visitChildren((_) => isLeaf = false);
      if (size <= height * _atomicRatio || isLeaf) {
        // 控件之间的空隙不当作断点。
        if (!(isLeaf && object is RenderConstrainedBox)) {
          result.add(LineBox(top, top + size, isText: false));
        }
        return;
      }
    }
    object.visitChildren(visit);
  }

  viewport.visitChildren(visit);
  result.sort((a, b) => a.top.compareTo(b.top));
  return result;
}

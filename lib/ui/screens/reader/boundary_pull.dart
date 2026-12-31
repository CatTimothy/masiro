import 'package:flutter/material.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

/// 章节边界拉动所处的阶段。
enum BoundaryPullPhase {
  /// 没有在拉动。
  idle,

  /// 用户正按住并拉动章节边界。
  dragging,

  /// 松手后未到阈值，页面回弹。
  canceling,

  /// 已达到阈值并触发切章（旧章还在，等新章加载）。
  committed,

  /// 点击边界触发的让位动画（不可打断）。
  tap,
}

/// 章节边界拉动控制器。
///
/// 左右模式和上下模式共用：累计手势、阻尼让位、松手判定、点击动画都在这里，
/// 保证两种模式手感一致，也避免“反拉时把翻页手势漏给 PageView/ScrollView”
/// 导致既翻页又切章的问题。
class ChapterBoundaryPull extends ChangeNotifier {
  ChapterBoundaryPull({
    required TickerProvider vsync,
    required this.onCommitted,
    required this.onInvalid,
    this.maxTravel = 140,
    this.readyTravel = 64,
    this.tapTravel = 92,
  }) : _animation = AnimationController(vsync: vsync) {
    _animation
      ..addListener(_onTick)
      ..addStatusListener(_onStatus);
  }

  /// 达到阈值（或点击动画结束）后真正切章。
  final void Function(bool next) onCommitted;

  /// 没有上一章/下一章，或关闭了自动翻章时触发；由调用方决定提示什么。
  final void Function(bool next) onInvalid;

  /// 页面最多让出的距离。阻尼后永远接近但不超过这个值。
  final double maxTravel;

  /// 松手触发切章所需的让位距离。
  final double readyTravel;

  /// 点击边界时让位的距离。
  final double tapTravel;

  final AnimationController _animation;

  /// 无动画模式：拖动时页面不动，松手后直接切章或留在原处，没有回弹。
  bool instant = false;

  double _raw = 0;

  /// 当前页面让出的距离（像素），所有布局都只用这个值。
  double travel = 0;

  /// 当前拉动的方向：true = 下一章，false = 上一章。
  bool next = false;

  BoundaryPullPhase phase = BoundaryPullPhase.idle;

  double _animFrom = 0;
  double _animTo = 0;
  Curve _curve = Curves.easeOut;
  VoidCallback? _onAnimationDone;
  bool _disposed = false;

  bool get visible => phase != BoundaryPullPhase.idle;

  bool get ready =>
      phase == BoundaryPullPhase.committed ||
      phase == BoundaryPullPhase.tap ||
      (phase == BoundaryPullPhase.dragging && damp(_raw) >= readyTravel);

  bool get isTap => phase == BoundaryPullPhase.tap;

  bool get isCommitted => phase == BoundaryPullPhase.committed;

  /// 动画期间的拖动一律吃掉，避免让位动画和翻页手势打架。
  bool get freezesDrag =>
      phase == BoundaryPullPhase.canceling ||
      phase == BoundaryPullPhase.committed ||
      phase == BoundaryPullPhase.tap;

  /// 阻尼：起点 1:1，越拉页面跟手越少，最大不超过 [maxTravel]。
  double damp(double raw) {
    final clamped = raw.clamp(0.0, 4000.0).toDouble();
    return maxTravel * clamped / (clamped + maxTravel);
  }

  /// 由滚动组件在每次手指位移时调用。
  ///
  /// 返回要交给底层滚动逻辑的位移：0 表示被本次拉动完全吃掉，
  /// 非 0 只会在“反拉把进度抵消完”后出现，让用户还能正常翻页。
  double intercept(ScrollMetrics position, double offset) {
    if (_disposed || offset == 0) {
      return 0;
    }
    if (freezesDrag) {
      return 0;
    }
    final atStart = position.pixels <= position.minScrollExtent + 0.5;
    final atEnd = position.pixels >= position.maxScrollExtent - 0.5;

    if (phase == BoundaryPullPhase.dragging) {
      final sameDir = next ? offset < 0 : offset > 0;
      if (sameDir) {
        _raw = (_raw + offset.abs()).clamp(0.0, 4000.0).toDouble();
      } else {
        final before = _raw;
        final left = _raw - offset.abs();
        if (left > 0) {
          _raw = left;
        } else {
          _raw = 0;
          travel = 0;
          phase = BoundaryPullPhase.idle;
          notifyListeners();
          // 抵消完后剩下的位移交还给滚动组件；方向与本次反向拖动一致。
          return next ? offset - before : offset + before;
        }
      }
      travel = instant ? 0 : damp(_raw);
      notifyListeners();
      return 0;
    }

    if (phase != BoundaryPullPhase.idle) {
      return 0;
    }

    // 注意：applyPhysicsToUserOffset 的 offset 是手指位移（和滚动方向相反）。
    // 在开头（上一章）向外拉是正位移，在末尾（下一章）向外拉是负位移。
    if (atStart && offset > 0) {
      next = false;
    } else if (atEnd && offset < 0) {
      next = true;
    } else {
      return offset;
    }
    _raw = offset.abs();
    travel = instant ? 0 : damp(_raw);
    phase = BoundaryPullPhase.dragging;
    notifyListeners();
    return 0;
  }

  /// 手指抬起（滚动结束）时调用。
  void endDrag({required bool canSwitch}) {
    if (_disposed || phase != BoundaryPullPhase.dragging) {
      return;
    }
    if (damp(_raw) >= readyTravel && canSwitch) {
      if (instant) {
        travel = tapTravel;
      }
      phase = BoundaryPullPhase.committed;
      notifyListeners();
      onCommitted(next);
      return;
    }
    final invalid = !canSwitch;
    if (instant) {
      reset();
      if (invalid) {
        onInvalid(next);
      }
      return;
    }
    _animateTo(
      0,
      newPhase: BoundaryPullPhase.canceling,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      onDone: () {
        _raw = 0;
        phase = BoundaryPullPhase.idle;
        notifyListeners();
      },
    );
    if (invalid) {
      onInvalid(next);
    }
  }

  /// 点击章节边界：先动画让位再切章（不可打断）；[animate] 为 false 时直接切章。
  void startTap(bool value, {required bool canSwitch, bool animate = true}) {
    if (_disposed || phase != BoundaryPullPhase.idle) {
      return;
    }
    if (!canSwitch) {
      onInvalid(value);
      return;
    }
    next = value;
    if (!animate) {
      travel = tapTravel;
      phase = BoundaryPullPhase.committed;
      notifyListeners();
      onCommitted(value);
      return;
    }
    _animateTo(
      tapTravel,
      newPhase: BoundaryPullPhase.tap,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      onDone: () {
        if (phase != BoundaryPullPhase.tap) {
          return;
        }
        phase = BoundaryPullPhase.committed;
        notifyListeners();
        onCommitted(value);
      },
    );
  }

  /// 重排/切章时丢弃当前拉动，不触发切章。
  void reset({bool notify = true}) {
    _onAnimationDone = null;
    _animation.stop(canceled: true);
    _raw = 0;
    travel = 0;
    phase = BoundaryPullPhase.idle;
    if (notify && !_disposed) {
      notifyListeners();
    }
  }

  void _animateTo(
    double target, {
    required BoundaryPullPhase newPhase,
    required Duration duration,
    required Curve curve,
    VoidCallback? onDone,
  }) {
    phase = newPhase;
    _animFrom = travel;
    _animTo = target;
    _curve = curve;
    _onAnimationDone = onDone;
    _animation.duration = duration;
    notifyListeners();
    _animation.forward(from: 0);
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || _disposed) {
      return;
    }
    final done = _onAnimationDone;
    _onAnimationDone = null;
    done?.call();
  }

  void _onTick() {
    if (_disposed) {
      return;
    }
    final t = _curve.transform(_animation.value);
    travel = _animFrom + (_animTo - _animFrom) * t;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _onAnimationDone = null;
    _animation
      ..removeListener(_onTick)
      ..removeStatusListener(_onStatus)
      ..dispose();
    super.dispose();
  }
}

/// 把章节边界拉动接到任意 Scrollable 上。
///
/// 放在物理链最外层：边界处的向外拖动全部吃掉（不再让 PageView/ScrollView
/// 真的越界或反向滚动），普通区域和向内拖动原样交给底层物理。
class ChapterBoundaryPullPhysics extends ScrollPhysics {
  const ChapterBoundaryPullPhysics({
    super.parent,
    required this.pull,
    this.springOverride,
    this.maxFlingVelocityLimit,
    this.dragThreshold,
  });

  final ChapterBoundaryPull pull;

  /// 仿真翻页用的软回弹；为空则沿用父级。
  final SpringDescription? springOverride;

  /// 仿真翻页时限制甩动速度，避免轻扫一下就直接翻过去。
  final double? maxFlingVelocityLimit;

  /// 仿真翻页时先移动这么多才判定为翻页拖动。
  final double? dragThreshold;

  @override
  ChapterBoundaryPullPhysics applyTo(ScrollPhysics? ancestor) {
    return ChapterBoundaryPullPhysics(
      parent: buildParent(ancestor),
      pull: pull,
      springOverride: springOverride,
      maxFlingVelocityLimit: maxFlingVelocityLimit,
      dragThreshold: dragThreshold,
    );
  }

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    return pull.intercept(position, offset);
  }

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) => true;

  @override
  SpringDescription get spring => springOverride ?? super.spring;

  @override
  double get maxFlingVelocity =>
      maxFlingVelocityLimit ?? super.maxFlingVelocity;

  @override
  double? get dragStartDistanceMotionThreshold =>
      dragThreshold ?? super.dragStartDistanceMotionThreshold;
}

/// 边界让位时显示的提示，放在页面让出来的空隙里，不压正文。
class ChapterBoundaryHint extends StatelessWidget {
  const ChapterBoundaryHint({
    super.key,
    required this.horizontal,
    required this.next,
    required this.rtl,
    required this.phase,
    required this.ready,
    required this.canSwitch,
  });

  final bool horizontal;
  final bool next;
  final bool rtl;
  final BoundaryPullPhase phase;
  final bool ready;

  /// 当前方向是否真的有相邻章节。最后一章往后、第一章往前时为 false。
  final bool canSwitch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurface;
    if (!canSwitch) {
      final localizations = context.localizations();
      final message = next
          ? localizations.noNextChapter
          : localizations.noPreviousChapter;
      final style = theme.textTheme.titleSmall?.copyWith(
        fontSize: horizontal ? 14 : 15,
        height: 1.15,
        color: color,
      );
      if (!horizontal) {
        return IgnorePointer(
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: style,
          ),
        );
      }
      // 左右模式的提示条很窄，横排长句会被裁掉；按竖排逐字显示。
      return IgnorePointer(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final rune in message.runes)
              Text(
                String.fromCharCode(rune),
                textAlign: TextAlign.center,
                style: style,
              ),
          ],
        ),
      );
    }
    final l = context.localizations();
    final destination =
        next ? l.boundaryNextChapter : l.boundaryPreviousChapter;
    // 英文词与词之间要空格，中文不用。
    final gap =
        Localizations.localeOf(context).languageCode == 'zh' ? '' : ' ';

    // 左右模式：右拉/左拉方向受 RTL 影响；上下模式只有上拉/下拉。
    // 下拉刷新式箭头：未到阈值时指向“手指拉的方向”，到阈值后翻成反方向
    // （提示“松开”），和详情页下拉刷新一致。
    final pullBack = horizontal && (next != rtl);
    final pullLeft = horizontal && pullBack;
    final arrowBack = horizontal ? (ready ? !pullBack : pullBack) : false;

    String action;
    String subtitleAction;
    String subtitleTail = '';
    if (phase == BoundaryPullPhase.tap) {
      action = l.boundaryEnter;
      subtitleAction = l.boundaryAboutToSwitch;
    } else if (phase == BoundaryPullPhase.committed) {
      action = l.boundaryEnter;
      subtitleAction = l.boundarySwitching;
    } else {
      if (ready) {
        action = l.boundaryReleaseEnter;
      } else {
        action = horizontal
            ? (pullLeft ? l.boundaryPullLeftEnter : l.boundaryPullRightEnter)
            : (next ? l.boundaryPullUpEnter : l.boundaryPullDownEnter);
      }
      subtitleAction = horizontal
          ? (pullLeft ? l.boundaryPullRightStay : l.boundaryPullLeftStay)
          : (next ? l.boundaryPullDownStay : l.boundaryPullUpStay);
      subtitleTail = l.boundaryInThisChapter;
    }

    final title = horizontal ? action : '$action$gap$destination';
    final subtitle = horizontal
        ? subtitleAction
        : (subtitleTail.isEmpty
            ? subtitleAction
            : '$subtitleAction$gap$subtitleTail');

    final titleStyle = theme.textTheme.titleSmall?.copyWith(
      fontSize: horizontal ? 14 : 15,
      height: 1.25,
      color: color,
    );
    final subtitleStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: 11,
      height: 1.2,
      color: color.withValues(alpha: 0.62),
    );

    final List<String> titleLines =
        horizontal ? [action, destination] : [title];
    final List<String> subtitleLines = horizontal
        ? [subtitleAction, if (subtitleTail.isNotEmpty) subtitleTail]
        : [subtitle];

    return IgnorePointer(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 已经触发切章：箭头换成加载指示，表示新章节正在读取。
          if (phase == BoundaryPullPhase.committed)
            SizedBox.square(
              dimension: 22,
              child: AppLoadingIndicator(strokeWidth: 2.4, color: color),
            )
          else
            Icon(
              horizontal
                  ? (arrowBack
                      ? Icons.arrow_back_rounded
                      : Icons.arrow_forward_rounded)
                  : (next
                      ? (ready
                          ? Icons.arrow_downward_rounded
                          : Icons.arrow_upward_rounded)
                      : (ready
                          ? Icons.arrow_upward_rounded
                          : Icons.arrow_downward_rounded)),
              size: 22,
              color: color,
            ),
          const SizedBox(height: 4),
          for (final line in titleLines)
            Text(
              line,
              style: titleStyle,
              textAlign: TextAlign.center,
              softWrap: false,
            ),
          const SizedBox(height: 1),
          for (final line in subtitleLines)
            Text(
              line,
              style: subtitleStyle,
              textAlign: TextAlign.center,
              softWrap: false,
            ),
        ],
      ),
    );
  }
}

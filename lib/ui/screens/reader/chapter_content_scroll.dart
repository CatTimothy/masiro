import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/debug_tools.dart';
import 'package:masiro/misc/helper.dart';
import 'package:masiro/misc/line_step.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/reader_font.dart';
import 'package:masiro/misc/render.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/screens/reader/reader_image_gesture.dart';
import 'package:masiro/ui/screens/reader/ruby_text.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

class ChapterContentScroll extends StatefulWidget {
  final ChapterContent content;

  /// 滚动进度变化（0~1），用于右侧章节进度条。
  final ValueChanged<double>? onProgressChanged;
  final EdgeInsets? padding;
  final ReadPosition position;
  final void Function(ReadPosition position)? onPositionChange;
  final int fontSize;

  /// 行高（字号的倍数）。
  final double lineHeight;

  /// 仅在「切换阅读方向」时递增；滚动过程中位置变化不会触发重建，
  /// 否则会形成 setState → 重建 → 重置滚动 → 再 setState 的循环。
  final int restoreToken;

  /// 是否显示原文段落之间的空行（阅读设置，默认隐藏）。
  final bool showOriginalBlank;

  /// 文内搜索高亮区间：elementIndex -> 元素内绝对字符区间。
  final Map<int, List<TextSearchRange>>? searchHighlights;
  final Color? searchHighlightColor;

  /// TTS 当前朗读句段的高亮区间。
  final Map<int, List<TextSearchRange>>? ttsHighlights;
  final Color? ttsHighlightColor;

  /// TTS 播放时点击正文，回调点击到的元素和字符偏移。
  final void Function(int elementIndex, int characterOffset)? onTtsTapPosition;

  /// 用户手动滚动（不是 TTS 自动跟随）。
  final VoidCallback? onUserScroll;

  /// 边界拉动用的滚动物理（由阅读页传入）。
  final ScrollPhysics? physics;

  /// 无动画模式下翻到章节开头/末尾后继续翻（true = 下一章）。
  final ValueChanged<bool>? onStepBoundary;

  /// 接在正文后面的内容（章末评论区），不计入阅读位置。
  final Widget? tail;

  /// 长按图片全屏查看；关闭后单击图片直接全屏查看。

  const ChapterContentScroll({
    super.key,
    required this.content,
    this.padding,
    this.position = startPosition,
    this.onPositionChange,
    this.onProgressChanged,
    required this.fontSize,
    this.lineHeight = readerDefaultLineHeight,
    this.restoreToken = 0,
    this.showOriginalBlank = false,
    this.searchHighlights,
    this.searchHighlightColor,
    this.ttsHighlights,
    this.ttsHighlightColor,
    this.onTtsTapPosition,
    this.onUserScroll,
    this.physics,
    this.onStepBoundary,
    this.tail,
  });

  @override
  State<ChapterContentScroll> createState() => ChapterContentScrollState();
}

class ChapterContentScrollState extends State<ChapterContentScroll> {
  /// 长按正文图片：全屏查看，单击留给外层切换顶栏/底栏
  /// （复用详情页封面的查看器，带返回/下载/黑底）。
  Widget _buildImage(BuildContext context, ImageContent image, Size windowSize) {
    void openImage() {
      context.push(
        RoutePath.imageViewer,
        extra: {'url': image.src},
      );
    }

    return ReaderImageGesture(
      onOpen: openImage,
      child: CachedImage(
        url: image.src,
        // 高度留空：按图片原始比例显示，不再撑满整屏导致上下大块留白。
        width: windowSize.width,
        height: null,
        fit: BoxFit.fitWidth,
      ),
    );
  }

  late final ItemScrollController itemScrollController;

  /// 列宽取整后，左右各加的零头（让满行左右边界对齐）。
  double _columnInset = 0;

  /// ListView 自身的 key，用于把元素位置换算成滚动偏移。
  final GlobalKey _listKey = GlobalKey();

  /// 每个内容元素一把 key：滚动到目标元素后可以读到它的真实布局偏移。
  final Map<int, GlobalKey> _elementKeys = <int, GlobalKey>{};

  /// 最近一次上报的位置（切换字号/空白开关后按它重新对齐）。
  ReadPosition? _lastReportedPosition;

  GlobalKey _elementKey(int index) =>
      _elementKeys.putIfAbsent(index, () => GlobalKey());

  /// 不占高度的元素：隐藏的空行和不显示的卷名。
  bool _isHidden(ChapterContentElement element) =>
      (element is HeadingContent && element.text.isEmpty) ||
      (isBlankTextElement(element) && !widget.showOriginalBlank);

  int get _itemCount =>
      widget.content.elements.length + (widget.tail == null ? 0 : 1);

  Widget _buildTail() => Padding(
        padding: EdgeInsets.only(
          left: widget.padding?.left ?? 0,
          right: widget.padding?.right ?? 0,
          top: 32,
        ),
        child: widget.tail,
      );

  /// 正文里可见的元素（不含章末评论区）。
  Iterable<ItemPosition> get _visibleElements =>
      itemPositionsListener.itemPositions.value
          .where((item) => item.index < widget.content.elements.length);

  /// 构建单个内容元素。
  ///
  /// 纯空白文本（源码里的空行）是否渲染由阅读设置决定：隐藏时给零高度，
  /// 显示时与原文一致地占一行（左右模式的分页器用同一开关）。
  Widget _buildElement(
    BuildContext context,
    int index,
    Size windowSize, {
    bool withKey = false,
  }) {
    if (index >= widget.content.elements.length) {
      return _buildTail();
    }
    final element = widget.content.elements[index];
    // 与测量（size.width - padding.left - padding.right）用同一对左右值，
    // 否则左右不等时会出现「量出来的宽度 ≠ 实际可用宽度」。
    final horizontalPadding = EdgeInsets.only(
      left: (widget.padding?.left ?? 0) + _columnInset,
      right: (widget.padding?.right ?? 0) + _columnInset,
    );
    final Widget child;
    if (_isHidden(element)) {
      child = const SizedBox.shrink();
    } else {
      child = switch (element) {
        HeadingContent() => Builder(
            builder: (context) {
              final ttsRanges = widget.ttsHighlights?[index];
              final headingStyle = chapterHeadingStyle(style, element.level);
              final heading = Padding(
                padding: EdgeInsets.only(
                  left: horizontalPadding.left,
                  right: horizontalPadding.right,
                  bottom: chapterHeadingGap(headingStyle),
                ),
                child: widget.onTtsTapPosition == null
                    ? Text(
                        element.text,
                        style: ttsRanges != null && ttsRanges.isNotEmpty
                            ? headingStyle.copyWith(
                                backgroundColor: widget.ttsHighlightColor,
                              )
                            : headingStyle,
                      )
                    : GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () =>
                            widget.onTtsTapPosition!(index, 0),
                        child: Text(
                          element.text,
                          style: ttsRanges != null && ttsRanges.isNotEmpty
                              ? headingStyle.copyWith(
                                  backgroundColor:
                                      widget.ttsHighlightColor,
                                )
                              : headingStyle,
                        ),
                      ),
              );
              if (!element.ownPage) {
                return heading;
              }
              // 卷名单独占满一屏，居中显示。
              return ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: double.infinity,
                  minHeight: windowSize.height,
                ),
                child: Center(heightFactor: 1, child: heading),
              );
            },
          ),
        TextContent() => Padding(
            padding: horizontalPadding,
            child: LinkedRubyText(
              element: element,
              elementIndex: index,
              style: style,
              searchRanges: widget.searchHighlights?[index],
              searchHighlightColor: widget.searchHighlightColor,
              ttsRanges: widget.ttsHighlights?[index],
              ttsHighlightColor: widget.ttsHighlightColor,
              onTtsTapPosition: widget.onTtsTapPosition,
            ),
          ),
        // 图片铺满宽度：上下模式不再受左右留白影响。
        ImageContent() => _buildImage(context, element, windowSize),
      };
    }
    // 实测用：拿到每个元素的真实位置，位置还原不再依赖 TextPainter 估算。
    if (!withKey) {
      return child;
    }
    return KeyedSubtree(key: _elementKey(index), child: child);
  }

  /// 鸿蒙走普通 ListView，需要自己算初始滚动偏移，
  /// 否则切换阅读方向后会从本章第一行开始。
  late ScrollController listController = ScrollController();
  bool _ohosOffsetReady = false;
  Size? _lastViewportSize;

  /// 反复旋转时复用的锚点：没有翻页/滚动就不要重新算（否则每次都会漂）。
  ReadPosition? _rotationAnchor;
  double _lastEmittedProgress = -1;
  int _lastLoggedElement = -1;

  /// 视口中间那一段的排版结果。滚动时每帧都要反算字符位置，
  /// 同一段没变就复用，避免每帧重新排版整段文字。
  TextPainter? _middlePainter;
  (ChapterContentElement, TextStyle, double)? _middlePainterKey;

  void _clearMiddlePainter() {
    _middlePainter?.dispose();
    _middlePainter = null;
    _middlePainterKey = null;
  }

  int _middleCharacterIndex(
    ChapterContentElement element,
    double width,
    double dy,
  ) {
    final key = _middlePainterKey;
    if (key == null ||
        !identical(key.$1, element) ||
        key.$2 != style ||
        key.$3 != width) {
      _clearMiddlePainter();
      _middlePainter = layoutTextPainter(chapterTextSpan(element, style), width);
      _middlePainterKey = (element, style, width);
    }
    return _middlePainter!.getPositionForOffset(Offset(0, dy)).offset;
  }
  int _lastReportedIndex = -1;
  int? _lastReportedChar;
  late final ItemPositionsListener itemPositionsListener;

  late TextStyle style;

  late (int, double) Function() getScrollListInitialPosition;

  /// 元素里的文字（标题块与正文都算文字；图片返回 null）。
  String? _textOf(ChapterContentElement element) {
    return switch (element) {
      TextContent() => element.text,
      HeadingContent() => element.text,
      ImageContent() => null,
    };
  }

  /// 某个元素顶部在滚动内容里的真实偏移；元素还没被 ListView 建出来时返回 null。
  ///
  /// 这是「实测」而不是估算：图片加载后高度会变，用 TextPainter 估的偏移
  /// 会越滚越偏（表现就是切方向后差半页）。
  double? _measuredElementOffset(int index) {
    final childContext = _elementKeys[index]?.currentContext;
    final listContext = _listKey.currentContext;
    if (childContext == null || listContext == null) {
      return null;
    }
    if (!listController.hasClients) {
      return null;
    }
    final child = childContext.findRenderObject();
    final listBox = listContext.findRenderObject();
    if (child is! RenderBox || listBox is! RenderBox) {
      return null;
    }
    if (!child.attached || !listBox.attached) {
      return null;
    }
    final dy = child.localToGlobal(Offset.zero).dy -
        listBox.localToGlobal(Offset.zero).dy;
    final paddingTop = widget.padding?.top ?? 0;
    return listController.position.pixels + dy - paddingTop;
  }

  /// 当前屏幕顶端所在的元素（顶部已滚过的最后一个元素）。
  ({int index, double offset})? _firstVisibleElement(double pixels) {
    ({int index, double offset})? above;
    ({int index, double offset})? below;
    for (final index in _elementKeys.keys) {
      final offset = _measuredElementOffset(index);
      if (offset == null) {
        continue;
      }
      if (offset <= pixels) {
        if (above == null || offset > above.offset) {
          above = (index: index, offset: offset);
        }
      } else if (below == null || offset < below.offset) {
        below = (index: index, offset: offset);
      }
    }
    return above ?? below;
  }

  /// 元素内第 [dyInElement] 像素处对应的字符下标。
  int _characterIndexAt(int index, double dyInElement) {
    final element = widget.content.elements[index];
    final text = _textOf(element);
    if (text == null || text.isEmpty) {
      return 0;
    }
    final size = MediaQuery.sizeOf(context);
    final padding = widget.padding ?? EdgeInsets.zero;
    final width = size.width - padding.left - padding.right - _columnInset * 2;
    final painter = TextPainter(
      text: chapterTextSpan(element, style),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: width);
    final dy = dyInElement.clamp(0.0, painter.height);
    return painter.getPositionForOffset(Offset(0, dy)).offset;
  }

  /// 元素内某个字符相对元素顶部的像素偏移。
  double _offsetWithinElement(int index, int charIndex) {
    final element = widget.content.elements[index];
    final text = _textOf(element);
    if (text == null || charIndex <= 0) {
      return 0;
    }
    final size = MediaQuery.sizeOf(context);
    final padding = widget.padding ?? EdgeInsets.zero;
    final width = size.width - padding.left - padding.right - _columnInset * 2;
    final painter = TextPainter(
      text: chapterTextSpan(element, style),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: width);
    final caret = charIndex.clamp(0, text.length);
    return painter.getOffsetForCaret(TextPosition(offset: caret), Rect.zero).dy;
  }

  /// 当前视口「顶部」对应的位置（方向切换时用它当锚点，避免用中间位置造成偏移）。
  /// 刚按外部位置对齐过、用户还没手动滚动时记录的位置。
  /// 方向切换优先用它，避免被「可见项测量」的误差带偏。
  ReadPosition? _anchorOverride;

  ReadPosition? topVisiblePosition() {
    final override = _anchorOverride;
    if (override != null) {
      return override;
    }
    // 鸿蒙：普通 ListView，按像素反推顶部位置。
    if (isOhos) {
      if (!mounted || !listController.hasClients) {
        return null;
      }
      final loc = _measuredPosition(listController.position.pixels);
      if (loc == null) {
        return null;
      }
      return ReadPosition(
        elementIndex: loc.index,
        elementTopOffset: 0,
        elementCharacterIndex: loc.charIndex,
        articleCharacterIndex: loc.charIndex,
      );
    }
    // 安卓：ScrollablePositionedList，用可见项里最靠上的那一项当锚点。
    if (!mounted) {
      return null;
    }
    final visible = _visibleElements;
    if (visible.isEmpty || widget.content.elements.isEmpty) {
      return null;
    }
    ItemPosition? top;
    for (final position in visible) {
      if (position.itemLeadingEdge <= 0 &&
          (top == null || position.itemLeadingEdge > top.itemLeadingEdge)) {
        top = position;
      }
    }
    top ??= visible.reduce(
      (a, b) => a.itemLeadingEdge < b.itemLeadingEdge ? a : b,
    );
    return ReadPosition(
      elementIndex: top.index,
      elementTopOffset: 0,
      elementCharacterIndex: 0,
      articleCharacterIndex: 0,
    );
  }

  /// 用实测位置反推当前阅读位置；元素都没建出来时返回 null。
  ({int index, int? charIndex})? _measuredPosition(double pixels) {
    if (!listController.hasClients) {
      return null;
    }
    final first = _firstVisibleElement(pixels);
    if (first == null) {
      return null;
    }
    final dy = pixels - first.offset;
    return (index: first.index, charIndex: _characterIndexAt(first.index, dy));
  }

  /// 估算：由滚动像素反推「元素 + 元素内字符」（实测不可用时的兜底）。
  ({int index, int? charIndex}) _positionForOffset(double pixels) {
    final elements = widget.content.elements;
    if (elements.isEmpty) {
      return (index: 0, charIndex: null);
    }
    final size = MediaQuery.sizeOf(context);
    final padding = widget.padding ?? EdgeInsets.zero;
    final width = size.width - padding.left - padding.right - _columnInset * 2;
    final target = pixels - padding.top;
    var acc = 0.0;
    for (var i = 0; i < elements.length; i++) {
      final element = elements[i];
      if (_isHidden(element)) {
        // 隐藏时不渲染，测高也要跳过，否则位置会越算越靠后。
        continue;
      }
      final text = _textOf(element);
      if (text != null) {
        final painter = TextPainter(
          text: chapterTextSpan(element, style),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: width);
        final next = acc + painter.height;
        if (next >= target) {
          final dy = (target - acc).clamp(0.0, painter.height);
          final caret = painter.getPositionForOffset(Offset(0, dy)).offset;
          return (index: i, charIndex: caret);
        }
        acc = next;
      } else if (element is ImageContent) {
        final next = acc + width * 0.75;
        if (next >= target) {
          return (index: i, charIndex: null);
        }
        acc = next;
      }
    }
    return (index: elements.length - 1, charIndex: null);
  }

  /// 估算鸿蒙 ListView 的初始滚动偏移：累加前面文本元素的高度。
  double _ohosInitialOffset() {
    final size = MediaQuery.of(context).size;
    final padding = widget.padding ?? EdgeInsets.zero;
    final width = size.width - padding.left - padding.right - _columnInset * 2;
    final elements = widget.content.elements;
    final index = widget.position.elementIndex.clamp(0, elements.length - 1);
    // 上下模式自己上报的像素偏移可直接精确还原。
    if (widget.position.elementTopOffset > 0) {
      return widget.position.elementTopOffset;
    }
    if (index == 0) {
      return 0;
    }
    var offset = 0.0;
    for (var i = 0; i < index; i++) {
      final element = elements[i];
      if (_isHidden(element)) {
        continue;
      }
      final text = _textOf(element);
      if (text != null) {
        final painter = TextPainter(
          text: chapterTextSpan(element, style),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: width);
        offset += painter.height;
      } else if (element is ImageContent) {
        // 图片以 4:3 估算高度：图片的真实高度要等加载后才知道。
        offset += width * 0.75;
      }
    }
    final current = elements[index];
    if (_textOf(current) != null &&
        widget.position.elementCharacterIndex != null) {
      offset += _offsetWithinElement(index, widget.position.elementCharacterIndex!);
    }
    return offset < 0 ? 0 : offset;
  }

  TextStyle _resolveStyle() => readerTextStyle(
        context,
        fontSize: widget.fontSize,
        lineHeight: widget.lineHeight,
      );

  /// 改字号/行高时固定住的「视口顶端」；用户滚动前一直复用，
  /// 连续拖动滑块不会一点点漂移。
  ({int index, int charIndex, double edge})? _reflowAnchor;

  double get _viewportHeight {
    final box = context.findRenderObject();
    return box is RenderBox && box.hasSize
        ? box.size.height
        : MediaQuery.sizeOf(context).height;
  }

  /// 视口顶端所在的元素，以及顶端那一行的首字符（非鸿蒙）。
  ({int index, int charIndex, double edge})? _topAnchor() {
    ItemPosition? top;
    for (final item in itemPositionsListener.itemPositions.value) {
      if (item.index < widget.content.elements.length &&
          item.itemTrailingEdge > 0 &&
          (top == null || item.itemLeadingEdge < top.itemLeadingEdge)) {
        top = item;
      }
    }
    if (top == null) {
      return null;
    }
    final edge = top.itemLeadingEdge;
    return (
      index: top.index,
      charIndex: edge < 0
          ? _characterIndexAt(top.index, -edge * _viewportHeight)
          : 0,
      edge: edge,
    );
  }

  /// 重排次数，用作列表的 key。
  ///
  /// 不能只调 jumpTo：列表会沿用旧字号下的段落位移，补正后会偏出好几段。
  /// 换 key 重建并以锚点为初始位置，同一帧内就位。
  int _reflowCount = 0;

  /// 锚点在当前样式下对应的列表初始位置（需在 [_columnInset] 更新后调用）。
  (int, double) _reflowInitialPosition(
    ({int index, int charIndex, double edge}) anchor,
  ) {
    final alignment = anchor.charIndex > 0
        ? -_offsetWithinElement(anchor.index, anchor.charIndex) /
            _viewportHeight
        : anchor.edge;
    return (anchor.index, alignment);
  }

  /// 当前视口正中那一行对应的位置（取不到时返回 null）。
  ReadPosition? _currentMiddlePosition() {
    if (isOhos) {
      if (!listController.hasClients) {
        return null;
      }
      final pixels = listController.position.pixels +
          listController.position.viewportDimension / 2;
      final loc = _measuredPosition(pixels);
      if (loc == null) {
        return null;
      }
      return ReadPosition(
        elementIndex: loc.index,
        elementTopOffset: 0,
        elementCharacterIndex: loc.charIndex,
      );
    }
    return _lastReportedPosition;
  }

  /// 非鸿蒙（ScrollablePositionedList）：把 [position] 那一行放到视口正中。
  void _alignPositionedListToMiddle(ReadPosition position) {
    if (!itemScrollController.isAttached) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _alignPositionedListToMiddle(position);
        }
      });
      return;
    }
    final viewport = MediaQuery.sizeOf(context).height;
    if (viewport <= 0) {
      return;
    }
    final index = position.elementIndex
        .clamp(0, widget.content.elements.length - 1);
    final dy = _offsetWithinElement(index, position.elementCharacterIndex ?? 0);
    final alignment = (viewport / 2 - dy) / viewport;
    itemScrollController.jumpTo(index: index, alignment: alignment);
    getIt<Logger>().i(
      'reader-diag: positioned list rotate align e=$index '
      'c=${position.elementCharacterIndex} alignment=${alignment.toStringAsFixed(3)}',
    );
  }

  /// 跳到 [position] 指向的元素，再用实测位置校正（图片高度不确定，估算只能当起点）。
  void _alignToPosition(
    ReadPosition position,
    int attempts, {
    bool center = false,
  }) {
    if (!mounted) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !listController.hasClients) {
        return;
      }
      final positionState = listController.position;
      final total = widget.content.elements.length;
      if (total == 0) {
        return;
      }
      final index = position.elementIndex.clamp(0, total - 1);
      final measured = _measuredElementOffset(index);
      if (measured == null) {
        // 目标元素还没建出来：先按比例滚过去，下一帧再测。
        if (attempts <= 1) {
          return;
        }
        final ratio = (index + 0.5) / total;
        final max = positionState.maxScrollExtent;
        listController.jumpTo((max * ratio).clamp(0.0, max));
        _alignToPosition(position, attempts - 1, center: center);
        return;
      }
      final target = measured +
          _offsetWithinElement(index, position.elementCharacterIndex ?? 0) -
          (center ? positionState.viewportDimension / 2 : 0);
      final delta = target - listController.position.pixels;
      getIt<Logger>().i(
        'reader-diag: align pos=(e${position.elementIndex},'
        'c${position.elementCharacterIndex}) center=$center '
        'target=${target.toStringAsFixed(1)} '
        'pixels=${listController.position.pixels.toStringAsFixed(1)} '
        'delta=${delta.toStringAsFixed(1)}',
      );
      if (delta.abs() > 0.5) {
        final max = positionState.maxScrollExtent;
        listController.jumpTo(
          (listController.position.pixels + delta).clamp(0.0, max),
        );
      }
      // 再校正一次：第一帧图片可能还没布局完。
      if (attempts > 1) {
        _alignToPosition(position, attempts - 1, center: center);
      }
    });
  }

  /// 右侧进度条拖到某个比例：跳到对应元素。
  /// TTS 自动跟随当前朗读位置：滚动到对应元素/字符，尽量放在视口中部。
  void revealPosition(ReadPosition position, {int attempt = 0}) {
    if (!mounted) return;
    if (isOhos) {
      _alignToPosition(position, 3, center: true);
      return;
    }
    if (!itemScrollController.isAttached) {
      if (attempt < 6) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) revealPosition(position, attempt: attempt + 1);
        });
      }
      return;
    }
    final visible = itemPositionsListener.itemPositions.value.any(
      (item) =>
          item.index == position.elementIndex &&
          item.itemTrailingEdge > 0 &&
          item.itemLeadingEdge < 1,
    );
    if (visible) return;
    _alignPositionedListToMiddle(position);
  }

  void seekToRatio(double ratio) {
    final clamped = ratio.clamp(0.0, 1.0);
    _reflowAnchor = null;
    // 鸿蒙走普通 ListView：按像素比例跳，进度才和滚动位置一致。
    if (isOhos) {
      if (!listController.hasClients) {
        return;
      }
      _lastEmittedProgress = clamped;
      final max = listController.position.maxScrollExtent - _tailSpace;
      listController.animateOrJumpTo(
        context,
        max * clamped,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
      return;
    }
    final total = widget.content.elements.length;
    if (total == 0 || !itemScrollController.isAttached) {
      return;
    }
    final index = (clamped * (total - 1)).round();
    if (reduceMotionOf(context)) {
      itemScrollController.jumpTo(index: index);
      return;
    }
    itemScrollController.scrollTo(
      index: index,
      alignment: 0,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    );
  }

  @override
  void initState() {
    super.initState();

    itemScrollController = ItemScrollController();

    itemPositionsListener = ItemPositionsListener.create()
      ..itemPositions.addListener(_onItemPositionsChange);

    getScrollListInitialPosition = onceFn<(int, double)>(
      () => _positionToScrollItemIndexAndAlignment(widget.position),
    );
    // 首次进入上下模式（不是复用 State）：同样记住这个锚点，
    // 用户未滚动前方向切换直接用它，避免可见项测量误差。
    _anchorOverride = widget.position;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    style = _resolveStyle();
    final viewportSize = MediaQuery.sizeOf(context);
    final sizeChanged =
        _lastViewportSize != null && _lastViewportSize != viewportSize;
    _lastViewportSize = viewportSize;
    if (sizeChanged) {
      _reflowAnchor = null;
      _fillPending = true;
      // 旋转/分屏：宽度变了，同一像素偏移对应不同的内容。
      // 取「视口中间那一行」重新对齐到中间，内容才不会跳走。
      final middle = _currentMiddlePosition() ??
          _lastReportedPosition ??
          widget.position;
      final saved = _rotationAnchor;
      // 没有真正移动（位置只差一两个元素）就复用上次的锚点，不再重算。
      final reuse = saved != null &&
          (saved.elementIndex - middle.elementIndex).abs() <= 2;
      final target = reuse ? saved : middle;
      _rotationAnchor = target;
      getIt<Logger>().i(
        'reader-diag: viewport size changed '
        'middle=(e${middle.elementIndex},c${middle.elementCharacterIndex}) '
        'reuse=$reuse '
        'target=(e${target.elementIndex},c${target.elementCharacterIndex})',
      );
      if (isOhos) {
        _alignToPosition(target, 2, center: true);
      } else {
        _alignPositionedListToMiddle(target);
      }
    }
    // 鸿蒙 ListView 需要初始偏移：在 style 就绪后计算一次，
    // 否则切换阅读方向会从本章第一行开始。
    if (isOhos && !_ohosOffsetReady) {
      _ohosOffsetReady = true;
      final offset = _ohosInitialOffset();
      listController.dispose();
      listController = ScrollController(initialScrollOffset: offset);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!listController.hasClients) {
          return;
        }
        final max = listController.position.maxScrollExtent - _tailSpace;
        if (max > 0) {
          final ratio =
              (listController.position.pixels / max).clamp(0.0, 1.0);
          if ((ratio - _lastEmittedProgress).abs() > 0.005) {
            _lastEmittedProgress = ratio;
            widget.onProgressChanged?.call(ratio);
          }
        }
      });
      getIt<Logger>().i(
        'reader-diag: ohos scroll init '
        'pos=(e${widget.position.elementIndex},c${widget.position.elementCharacterIndex},'
        't${widget.position.elementTopOffset.toStringAsFixed(1)}) '
        'elements=${widget.content.elements.length} '
        'initialOffset=${offset.toStringAsFixed(1)} fontSize=${widget.fontSize}',
      );
      // 估算只当起点：等元素建出来后用实测位置校正。
      // 位置自带像素偏移（从上下模式离开时记下的）就按像素还原，
      // 不要再按字符对齐，否则会被估算误差拉偏几十像素。
      if (widget.position.elementTopOffset <= 0) {
        _alignToPosition(widget.position, 3);
      }
    }
  }

  @override
  void didUpdateWidget(covariant ChapterContentScroll oldWidget) {
    super.didUpdateWidget(oldWidget);
    _clearMiddlePainter();

    if (oldWidget.fontSize != widget.fontSize ||
        oldWidget.lineHeight != widget.lineHeight ||
        oldWidget.showOriginalBlank != widget.showOriginalBlank) {
      // 字号/行高/空行开关会改变整体高度，要重新对齐，内容才不会跳走。
      _fillPending = true;
      if (isOhos) {
        style = _resolveStyle();
        // 按最近上报的“视口中间那一行”对齐到中间。
        _alignToPosition(
          _lastReportedPosition ?? widget.position,
          2,
          center: true,
        );
      } else {
        // 锚点要用旧样式计算，必须在更新 style 之前取。
        _reflowAnchor ??= _topAnchor();
        style = _resolveStyle();
        if (_reflowAnchor != null) {
          _reflowCount++;
        }
      }
    }

    // 切换阅读方向时外层会用同一把 GlobalKey 复用本 State，
    // 必须按新位置重建滚动控制，否则会沿用上一次的位置。
    if (oldWidget.restoreToken != widget.restoreToken) {
      _fillPending = true;
      _anchorOverride = widget.position;
      _reflowAnchor = null;
      _lastEmittedProgress = -1;
      _lastReportedIndex = -1;
      _lastReportedChar = null;
      if (isOhos) {
        final offset = _ohosInitialOffset();
        if (listController.hasClients) {
          listController.dispose();
        }
        listController = ScrollController(initialScrollOffset: offset);
        getIt<Logger>().i(
          'reader-diag: ohos scroll re-init '
          'pos=(e${widget.position.elementIndex},c${widget.position.elementCharacterIndex},'
          't${widget.position.elementTopOffset.toStringAsFixed(1)}) '
          'initialOffset=${offset.toStringAsFixed(1)}',
        );
        setState(() {});
        // 位置自带上下模式的像素偏移时直接按像素还原（最精确）；
        // 只有从左右模式过来（没有像素）才按「元素 + 字符」对到页首。
        if (widget.position.elementTopOffset <= 0) {
          _alignToPosition(widget.position, 3);
        }
      } else {
        void restore() {
          if (!itemScrollController.isAttached) {
            return;
          }
          final (index, alignment) =
              _positionToScrollItemIndexAndAlignment(widget.position);
          _anchorOverride = widget.position;
          itemScrollController.jumpTo(index: index, alignment: alignment);
          getIt<Logger>().i(
            'reader-diag: positioned list re-init index=$index '
            'alignment=${alignment.toStringAsFixed(3)}',
          );
        }

        if (itemScrollController.isAttached) {
          restore();
        } else {
          WidgetsBinding.instance.addPostFrameCallback((_) => restore());
        }
      }
    }
  }

  @override
  void dispose() {
    _clearMiddlePainter();
    _clipBottom.dispose();
    listController.dispose();
    itemPositionsListener.itemPositions.removeListener(_onItemPositionsChange);
    super.dispose();
  }

  /// 无动画模式：滑动一次直接跳一屏，落点对齐到行首。
  bool _stepMode = false;
  double _stepDrag = 0;
  double _wheelDelta = 0;
  DateTime? _lastWheelStepAt;
  bool _clipScheduled = false;

  /// 底部被切到一半的那一行从哪里开始隐藏。
  final ValueNotifier<double?> _clipBottom = ValueNotifier<double?>(null);

  ScrollPosition? _scrollPosition() {
    ScrollPosition? found;
    void visit(Element element) {
      if (found != null) {
        return;
      }
      if (element is StatefulElement && element.state is ScrollableState) {
        found = (element.state as ScrollableState).position;
        return;
      }
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
    return found;
  }

  /// 列表实际使用的上下留白。
  ///
  /// 无动画模式在章末多留一屏空白：最后一次也能完整翻到下一个断点，
  /// 不会因为剩下的内容不够一屏而只挪一小段。
  EdgeInsets get _listPadding {
    final padding = widget.padding ?? EdgeInsets.zero;
    return EdgeInsets.only(
      top: padding.top,
      bottom: padding.bottom + _tailSpace,
    );
  }

  double get _tailSpace => _stepMode ? MediaQuery.sizeOf(context).height : 0;

  /// 刚打开、换字号或旋转后，若停在章末的大片空白上就往回补满一屏。
  bool _fillPending = true;

  void _fillLastScreen(List<LineBox> lines, double height) {
    final position = _scrollPosition();
    if (position == null || !position.hasContentDimensions) {
      return;
    }
    // 后面还有没建出来的内容时不处理。
    if (position.maxScrollExtent - position.pixels > _listPadding.bottom + 1) {
      return;
    }
    final delta = fillLastScreenDelta(lines, height);
    if (delta != null) {
      position.jumpTo(
        (position.pixels + delta).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
    }
  }

  /// 翻一屏；到头后交给 [ChapterContentScroll.onStepBoundary]。
  void _stepPage(bool next) {
    final box = context.findRenderObject();
    final position = _scrollPosition();
    if (box is! RenderBox || !box.hasSize || position == null) {
      return;
    }
    final height = box.size.height;
    final padding = _listPadding;
    final lines = collectLineBoxes(box);
    final remaining = next
        ? position.maxScrollExtent - position.pixels
        : position.pixels - position.minScrollExtent;
    var delta = stepScrollDelta(lines, height, next: next);
    if (delta == null) {
      // 只剩留白时直接当作到头；图片还没加载出来时先把剩余部分翻完。
      if (remaining <= (next ? padding.bottom : 0) + 1) {
        widget.onStepBoundary?.call(next);
        return;
      }
      final rest = remaining < height * 0.9 ? remaining : height * 0.9;
      delta = next ? rest : -rest;
    } else if (!next && remaining + delta <= padding.top + 1) {
      // 回到章首时把顶部留白也露出来。
      delta = -remaining;
    }
    if (remaining <= 1) {
      widget.onStepBoundary?.call(next);
      return;
    }
    _anchorOverride = null;
    _reflowAnchor = null;
    _fillPending = false;
    position.jumpTo(
      (position.pixels + delta).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  void _onStepWheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) {
      return;
    }
    final now = DateTime.now();
    final last = _lastWheelStepAt;
    // 触控板/高精度滚轮一次会送来很多小事件，合并成一屏。
    if (last != null && now.difference(last).inMilliseconds < 180) {
      _wheelDelta = 0;
      return;
    }
    final dy = event.scrollDelta.dy;
    _wheelDelta = _wheelDelta * dy < 0 ? dy : _wheelDelta + dy;
    if (_wheelDelta.abs() < stepDragThreshold) {
      return;
    }
    _lastWheelStepAt = now;
    final next = _wheelDelta > 0;
    _wheelDelta = 0;
    _stepPage(next);
  }

  void _scheduleClipUpdate() {
    if (_clipScheduled) {
      return;
    }
    _clipScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _clipScheduled = false;
      if (!mounted) {
        return;
      }
      final box = context.findRenderObject();
      if (!_stepMode || box is! RenderBox || !box.hasSize) {
        _clipBottom.value = null;
        return;
      }
      if (_fillPending) {
        _fillPending = false;
        _fillLastScreen(collectLineBoxes(box), box.size.height);
      }
      _clipBottom.value = cutLineTop(collectLineBoxes(box), box.size.height);
    });
  }

  /// 无动画模式外壳：关闭跟手滚动，改成一次一屏。
  Widget _wrapStepMode(Widget list) {
    _scheduleClipUpdate();
    return NotificationListener<Notification>(
      onNotification: (notification) {
        if (notification is ScrollNotification ||
            notification is ScrollMetricsNotification) {
          _scheduleClipUpdate();
        }
        return false;
      },
      child: Listener(
        onPointerSignal: _onStepWheel,
        child: GestureDetector(
          supportedDevices: stepDragDevices,
          onVerticalDragStart: (_) => _stepDrag = 0,
          onVerticalDragUpdate: (details) => _stepDrag += details.delta.dy,
          onVerticalDragEnd: (_) {
            if (_stepDrag.abs() >= stepDragThreshold) {
              _stepPage(_stepDrag < 0);
            }
          },
          child: ValueListenableBuilder<double?>(
            valueListenable: _clipBottom,
            child: list,
            builder: (context, bottom, child) => ClipRect(
              clipper: BottomLineClipper(bottom),
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _stepMode = reduceMotionOf(context);
    final list = _buildList(context);
    // 系统字体缩放已经算进 style，这里关掉，避免量高与实际渲染不一致。
    final unscaled = MediaQuery.withNoTextScaling(child: list);
    return _stepMode ? _wrapStepMode(unscaled) : unscaled;
  }

  Widget _buildList(BuildContext context) {
    final physics =
        _stepMode ? const NeverScrollableScrollPhysics() : widget.physics;
    final padding = widget.padding;
    final windowSize = MediaQuery.of(context).size;
    // 列宽取整：可用宽度裁到整数个汉字，零头左右平分 → 满行左右边界对齐。
    final availableWidth =
        windowSize.width - (padding?.left ?? 0) - (padding?.right ?? 0);
    _columnInset = cjkColumn(style, availableWidth).inset;


    final reflowAnchor = _reflowAnchor;
    final (initialIndex, initialAlignment) = reflowAnchor == null
        ? getScrollListInitialPosition()
        : _reflowInitialPosition(reflowAnchor);

    // 鸿蒙上 ScrollablePositionedList 渲染不出来（请求成功但正文空白），
    // 先用普通 ListView 对照验证：能显示正文即可确认问题出在该组件。
    if (isOhos) {
      return NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          // 只处理带方向的滚动更新；ScrollEnd（delta=0）会让比例回退，直接忽略。
          if (notification is! ScrollUpdateNotification ||
              (notification.scrollDelta ?? 0) == 0) {
            return false;
          }
          final metrics = notification.metrics;
          if (metrics.outOfRange) {
            return false;
          }
          final max = metrics.maxScrollExtent - _tailSpace;
          // ListView 分支没有 itemPositionsListener，需要自己上报阅读位置，
          // 否则切换方向时拿不到当前位置（会回到章首）。
          final total = widget.content.elements.length;
          if (max > 0 && total > 1) {
            // 以视口中间那一行为准（切方向时中间内容保持在视野里），
            // 像素偏移仍记录视口顶部，回到上下模式可以精确还原。
            final middlePixels =
                metrics.pixels + metrics.viewportDimension / 2;
            final loc = _measuredPosition(middlePixels) ??
                _positionForOffset(middlePixels);
            if (loc.index != _lastReportedIndex ||
                loc.charIndex != _lastReportedChar) {
              _lastReportedIndex = loc.index;
              _lastReportedChar = loc.charIndex;
              final reported = ReadPosition(
                elementIndex: loc.index,
                // 存像素偏移：回到上下模式时可直接精确还原。
                elementTopOffset: metrics.pixels,
                elementCharacterIndex: loc.charIndex,
              );
              _lastReportedPosition = reported;
              getIt<Logger>().i(
                'reader-diag: ohos position=(e${reported.elementIndex},'
                'c${reported.elementCharacterIndex}) '
                'pixels=${metrics.pixels.toStringAsFixed(1)} '
                'middlePixels=${middlePixels.toStringAsFixed(1)}',
              );
              widget.onPositionChange?.call(reported);
            }
          }
          if (max > 0) {
            final ratio = (metrics.pixels / max).clamp(0.0, 1.0);
            final delta = notification.scrollDelta ?? 0.0;
            // 图片懒加载会临时改变 maxScrollExtent，导致比例瞬间回退；
            // 按滚动方向做单调过滤，避免滑块来回抽搐。
            if (delta > 0 && ratio < _lastEmittedProgress) {
              return false;
            }
            if (delta < 0 && ratio > _lastEmittedProgress) {
              return false;
            }
            if ((ratio - _lastEmittedProgress).abs() > 0.005) {
              getIt<Logger>().i(
                'reader-diag: progress pixels=${metrics.pixels.toStringAsFixed(1)} '
                'max=${max.toStringAsFixed(1)} ratio=${ratio.toStringAsFixed(4)} '
                'delta=$delta last=${_lastEmittedProgress.toStringAsFixed(4)}',
              );
              _lastEmittedProgress = ratio;
              widget.onProgressChanged?.call(ratio);
            }
          }
          return false;
        },
        child: ListView.builder(
        key: _listKey,
        controller: listController,
        // 往回翻需要量到上一屏的行。
        cacheExtent: _stepMode ? windowSize.height * 1.5 : null,
        physics: physics,
        padding: _listPadding,
        itemCount: _itemCount,
        itemBuilder: (BuildContext context, int index) =>
            _buildElement(context, index, windowSize, withKey: true),
        ),
      );
    }

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is UserScrollNotification &&
            notification.direction != ScrollDirection.idle) {
          _anchorOverride = null;
          _reflowAnchor = null;
        }
        if (notification is ScrollStartNotification &&
            notification.dragDetails != null) {
          widget.onUserScroll?.call();
        }
        if (notification is ScrollUpdateNotification &&
            notification.dragDetails != null) {
          widget.onUserScroll?.call();
        }
        return false;
      },
      child: ScrollablePositionedList.builder(
        key: ValueKey(_reflowCount),
        initialScrollIndex: initialIndex,
        initialAlignment: initialAlignment,
        itemScrollController: itemScrollController,
        itemPositionsListener: itemPositionsListener,
        physics: physics,
        padding: _listPadding,
        itemCount: _itemCount,
        itemBuilder: (BuildContext context, int index) =>
            _buildElement(context, index, windowSize),
      ),
    );
  }

  (int, double) _positionToScrollItemIndexAndAlignment(ReadPosition position) {
    final size = MediaQuery.of(context).size;
    final padding = widget.padding ?? EdgeInsets.zero;
    final width = size.width - padding.left - padding.right - _columnInset * 2;
    final height = size.height;
    final index = position.elementIndex.clamp(0, widget.content.elements.length - 1);
    final element = widget.content.elements[index];

    switch (element) {
      case ImageContent():
        return (index, position.elementTopOffset / height);
      case HeadingContent():
      case TextContent():
        final topOffset = getTextElementTopOffset(
          chapterTextSpan(element, style),
          style,
          width,
          position.elementCharacterIndex ?? 0,
        );
        // 要让这个字落在视口顶部，元素顶部必须落到视口上方 topOffset 处，
        // 所以 alignment 取负值（0 会把元素顶部对到视口顶部，等于少滚 topOffset）。
        return (index, -topOffset / height);
    }
  }

  /// 按键翻页：每次滚动 [fraction] 屏（音量键 1/3 屏，PageUp/PageDown 近一屏）。
  /// 已经到头时交给 [ChapterContentScroll.onStepBoundary]。
  void scrollByPage(bool next, {double fraction = 1 / 3}) {
    if (_stepMode) {
      _stepPage(next);
      return;
    }
    _reflowAnchor = null;
    final box = context.findRenderObject();
    final viewport = box is RenderBox && box.hasSize
        ? box.size.height
        : MediaQuery.sizeOf(context).height;
    final delta = viewport * fraction;

    // 鸿蒙走普通 ListView，直接按像素滚动。
    if (isOhos) {
      if (!listController.hasClients) {
        return;
      }
      final position = listController.position;
      if ((next ? position.extentAfter : position.extentBefore) <= 1) {
        widget.onStepBoundary?.call(next);
        return;
      }
      final target = (position.pixels + (next ? delta : -delta))
          .clamp(position.minScrollExtent, position.maxScrollExtent);
      listController.animateOrJumpTo(
        context,
        target,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
      return;
    }

    if (!itemScrollController.isAttached) {
      return;
    }
    final positions = itemPositionsListener.itemPositions.value;
    if (positions.isEmpty) {
      return;
    }
    final position = _scrollPosition();
    if (position != null &&
        (next ? position.extentAfter : position.extentBefore) <= 1) {
      widget.onStepBoundary?.call(next);
      return;
    }
    // 以当前可见的第一个元素为锚点，把它的 leadingEdge 上移/下移。
    final anchor = positions.reduce(
      (a, b) => a.itemLeadingEdge < b.itemLeadingEdge ? a : b,
    );
    final alignment = anchor.itemLeadingEdge + (next ? -fraction : fraction);
    if (reduceMotionOf(context)) {
      itemScrollController.jumpTo(index: anchor.index, alignment: alignment);
      return;
    }
    itemScrollController.scrollTo(
      index: anchor.index,
      alignment: alignment,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  void _onItemPositionsChange() {
    final total = widget.content.elements.length;
    if (total > 1) {
      final positions = itemPositionsListener.itemPositions.value;
      if (positions.isNotEmpty) {
        final maxVisible = positions
            .map((position) => position.index)
            .reduce((a, b) => a > b ? a : b);
        widget.onProgressChanged?.call(
          (maxVisible / (total - 1)).clamp(0.0, 1.0),
        );
      }
    }
    if (widget.onPositionChange == null) {
      return;
    }

    final size = MediaQuery.of(context).size;
    final padding = widget.padding ?? EdgeInsets.zero;
    final width = size.width - padding.left - padding.right - _columnInset * 2;
    final height = size.height;

    // 以「视口中间那一行」为准：切到左右模式时能落在同一页上
    // （用视口顶部那一行的话，切过去时它往往已经掉到页底了）。
    final visible = _visibleElements;
    if (visible.isEmpty) {
      return;
    }
    ItemPosition? middleItem;
    for (final position in visible) {
      if (position.itemLeadingEdge <= 0.5 &&
          (middleItem == null ||
              position.itemLeadingEdge > middleItem.itemLeadingEdge)) {
        middleItem = position;
      }
    }
    middleItem ??= visible.reduce(
      (a, b) => a.itemLeadingEdge < b.itemLeadingEdge ? a : b,
    );

    final elements = widget.content.elements;
    final elementIndex = middleItem.index;
    final middleContent = elements[elementIndex];
    final elementOffset = middleItem.itemLeadingEdge * height;

    if (showDebugTools && elementIndex != _lastLoggedElement) {
      _lastLoggedElement = elementIndex;
      getIt<Logger>().i(
        'reader-diag: middle element=$elementIndex/${elements.length - 1} '
        'leading=${middleItem.itemLeadingEdge.toStringAsFixed(3)}',
      );
    }

    if (middleContent is ImageContent) {
      widget.onPositionChange!(
        ReadPosition(
          elementIndex: elementIndex,
          elementTopOffset: elementOffset,
        ),
      );
      return;
    }

    final middleText = _textOf(middleContent);
    if (middleText != null) {
      // 视口正中间在元素内的偏移（元素顶部可能已在视口上方）。
      final dyInElement = (0.5 - middleItem.itemLeadingEdge) * height;
      final elementCharacterIndex = _middleCharacterIndex(
        middleContent,
        width,
        dyInElement < 0 ? 0 : dyInElement,
      );
      widget.onPositionChange!(
        ReadPosition(
          elementIndex: elementIndex,
          elementTopOffset: elementOffset,
          elementCharacterIndex: elementCharacterIndex,
          articleCharacterIndex: getArticleCharacterIndex(
            elements,
            elementIndex,
            elementCharacterIndex,
          ),
        ),
      );
      return;
    }
  }
}


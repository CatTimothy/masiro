import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/helper.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/render.dart';
import 'package:masiro/misc/router.dart';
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

  /// 仅在「切换阅读方向」时递增；滚动过程中位置变化不会触发重建，
  /// 否则会形成 setState → 重建 → 重置滚动 → 再 setState 的循环。
  final int restoreToken;

  const ChapterContentScroll({
    super.key,
    required this.content,
    this.padding,
    this.position = startPosition,
    this.onPositionChange,
    this.onProgressChanged,
    required this.fontSize,
    this.restoreToken = 0,
  });

  @override
  State<ChapterContentScroll> createState() => ChapterContentScrollState();
}

class ChapterContentScrollState extends State<ChapterContentScroll> {
  /// 点击正文图片：全屏查看（复用详情页封面的查看器，带返回/下载/黑底）。
  Widget _buildImage(BuildContext context, ImageContent image, Size windowSize) {
    return GestureDetector(
      onTap: () => context.push(
        RoutePath.imageViewer,
        extra: {'url': image.src},
      ),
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

  /// 构建单个内容元素。
  ///
  /// 纯空白文本（源码换行/空行）直接给零高度：左右模式的分页器本来就跳过它们，
  /// 上下模式如果照常渲染，就会出现「两段之间一大片空白」且两模式对不上。
  Widget _buildElement(BuildContext context, int index, Size windowSize) {
    final element = widget.content.elements[index];
    if (isBlankTextElement(element)) {
      return const SizedBox.shrink();
    }
    return switch (element) {
      TextContent() => Padding(
          padding: EdgeInsets.symmetric(
            horizontal: widget.padding?.left ?? 0,
          ),
          child: Text(element.text, style: style),
        ),
      // 图片铺满宽度：上下模式不再受左右留白影响。
      ImageContent() => _buildImage(context, element, windowSize),
    };
  }

  /// 鸿蒙走普通 ListView，需要自己算初始滚动偏移，
  /// 否则切换阅读方向后会从本章第一行开始。
  late ScrollController listController = ScrollController();
  bool _ohosOffsetReady = false;
  double _lastEmittedProgress = -1;
  int _lastLoggedElement = -1;
  int _lastReportedIndex = -1;
  int? _lastReportedChar;
  late final ItemPositionsListener itemPositionsListener;

  late TextStyle style;

  late (int, double) Function() getScrollListInitialPosition;

  /// 由滚动像素反推「元素 + 元素内字符」：用于上报阅读位置。
  /// 返回 null 表示无法精确到字符（例如落在图片上）。
  ({int index, int? charIndex}) _positionForOffset(double pixels) {
    final elements = widget.content.elements;
    if (elements.isEmpty) {
      return (index: 0, charIndex: null);
    }
    final size = MediaQuery.sizeOf(context);
    final padding = widget.padding ?? EdgeInsets.zero;
    final width = size.width - padding.left - padding.right;
    final target = pixels - padding.top;
    var acc = 0.0;
    for (var i = 0; i < elements.length; i++) {
      final element = elements[i];
      if (isBlankTextElement(element)) {
        // 纯空白元素渲染成零高度，测高时也要跳过，否则位置会越算越靠后。
        continue;
      }
      if (element is TextContent) {
        final painter = TextPainter(
          text: TextSpan(text: element.text, style: style),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: width);
        final next = acc + painter.height;
        if (next >= target) {
          final dy = (target - acc).clamp(0.0, painter.height);
          final caret =
              painter.getPositionForOffset(Offset(0, dy)).offset;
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
    final width = size.width - padding.left - padding.right;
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
      if (isBlankTextElement(element)) {
        continue;
      }
      if (element is TextContent) {
        final painter = TextPainter(
          text: TextSpan(text: element.text, style: style),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: width);
        offset += painter.height;
      } else if (element is ImageContent) {
        // 图片以 4:3 估算高度：图片的真实高度要等加载后才知道。
        offset += width * 0.75;
      }
    }
    final current = elements[index];
    if (current is TextContent && widget.position.elementCharacterIndex != null) {
      final painter = TextPainter(
        text: TextSpan(text: current.text, style: style),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: width);
      final top = painter.getOffsetForCaret(
        TextPosition(offset: widget.position.elementCharacterIndex!),
        Rect.zero,
      ).dy;
      offset += top;
    }
    return offset < 0 ? 0 : offset;
  }

  /// 右侧进度条拖到某个比例：跳到对应元素。
  void seekToRatio(double ratio) {
    final clamped = ratio.clamp(0.0, 1.0);
    // 鸿蒙走普通 ListView：按像素比例跳，进度才和滚动位置一致。
    if (isOhos) {
      if (!listController.hasClients) {
        return;
      }
      _lastEmittedProgress = clamped;
      final max = listController.position.maxScrollExtent;
      listController.animateTo(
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

  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final defaultTextStyle = DefaultTextStyle.of(context).style;
    style = defaultTextStyle.copyWith(fontSize: widget.fontSize.toDouble());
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
        final max = listController.position.maxScrollExtent;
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
    }
  }

  @override
  void didUpdateWidget(covariant ChapterContentScroll oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.fontSize != widget.fontSize) {
      final defaultTextStyle = DefaultTextStyle.of(context).style;
      style = defaultTextStyle.copyWith(fontSize: widget.fontSize.toDouble());
    }

    // 切换阅读方向时外层会用同一把 GlobalKey 复用本 State，
    // 必须按新位置重建滚动控制，否则会沿用上一次的位置。
    if (oldWidget.restoreToken != widget.restoreToken) {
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
      } else {
        void restore() {
          if (!itemScrollController.isAttached) {
            return;
          }
          final (index, alignment) =
              _positionToScrollItemIndexAndAlignment(widget.position);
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
    listController.dispose();
    itemPositionsListener.itemPositions.removeListener(_onItemPositionsChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = widget.content;
    final padding = widget.padding;
    final elements = content.elements;
    final windowSize = MediaQuery.of(context).size;

    final (initialIndex, initialAlignment) = getScrollListInitialPosition();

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
          final max = metrics.maxScrollExtent;
          // ListView 分支没有 itemPositionsListener，需要自己上报阅读位置，
          // 否则切换方向时拿不到当前位置（会回到章首）。
          final total = widget.content.elements.length;
          if (max > 0 && total > 1) {
            // 按元素实际高度反推出「元素 + 字符」，定位可精确到行。
            final loc = _positionForOffset(metrics.pixels);
            if (loc.index != _lastReportedIndex ||
                loc.charIndex != _lastReportedChar) {
              _lastReportedIndex = loc.index;
              _lastReportedChar = loc.charIndex;
              widget.onPositionChange?.call(
                ReadPosition(
                  elementIndex: loc.index,
                  // 存像素偏移：回到上下模式时可直接精确还原。
                  elementTopOffset: metrics.pixels,
                  elementCharacterIndex: loc.charIndex,
                ),
              );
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
        controller: listController,
        padding: EdgeInsets.only(
          top: padding?.top ?? 0,
          bottom: padding?.bottom ?? 0,
        ),
        itemCount: elements.length,
        itemBuilder: (BuildContext context, int index) =>
            _buildElement(context, index, windowSize),
        ),
      );
    }

    return ScrollablePositionedList.builder(
      initialScrollIndex: initialIndex,
      initialAlignment: initialAlignment,
      itemScrollController: itemScrollController,
      itemPositionsListener: itemPositionsListener,
      padding: EdgeInsets.only(
        top: padding?.top ?? 0,
        bottom: padding?.bottom ?? 0,
      ),
      itemCount: elements.length,
      itemBuilder: (BuildContext context, int index) =>
          _buildElement(context, index, windowSize),
    );
  }

  (int, double) _positionToScrollItemIndexAndAlignment(ReadPosition position) {
    final size = MediaQuery.of(context).size;
    final padding = widget.padding ?? EdgeInsets.zero;
    final width = size.width - padding.left - padding.right;
    final height = size.height;
    final index = position.elementIndex.clamp(0, widget.content.elements.length - 1);
    final element = widget.content.elements[index];

    switch (element) {
      case ImageContent():
        return (index, position.elementTopOffset / height);
      case TextContent():
        final topOffset = getTextElementTopOffset(
          element.text,
          style,
          width,
          position.elementCharacterIndex ?? 0,
        );
        return (index, topOffset / height);
    }
  }

  /// 音量键翻页：上下滚动模式每次滚动 1/3 屏高，手感与左右翻页一致。
  void scrollByPage(bool next) {
    final viewport = MediaQuery.sizeOf(context).height;
    final delta = viewport / 3;

    // 鸿蒙走普通 ListView，直接按像素滚动。
    if (isOhos) {
      if (!listController.hasClients) {
        return;
      }
      final position = listController.position;
      final target = (position.pixels + (next ? delta : -delta))
          .clamp(position.minScrollExtent, position.maxScrollExtent);
      listController.animateTo(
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
    // 以当前可见的第一个元素为锚点，把它的 leadingEdge 上移/下移 1/3 屏。
    final anchor = positions.reduce(
      (a, b) => a.itemLeadingEdge < b.itemLeadingEdge ? a : b,
    );
    final alignment = anchor.itemLeadingEdge + (next ? -1 / 3 : 1 / 3);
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
    final width = size.width - padding.left - padding.right;
    final height = size.height;

    // Find item with the minimum `itemLeadingEdge` value,
    // as it represents the first visible item in the scroll list.
    final firstVisibleItem = itemPositionsListener.itemPositions.value
        .reduce((a, b) => a.itemLeadingEdge < b.itemLeadingEdge ? a : b);

    final elements = widget.content.elements;
    final elementIndex = firstVisibleItem.index;
    if (elementIndex != _lastLoggedElement) {
      _lastLoggedElement = elementIndex;
      getIt<Logger>().i(
        'reader-diag: visible element=$elementIndex/${elements.length - 1} '
        'leading=${firstVisibleItem.itemLeadingEdge.toStringAsFixed(3)}',
      );
    }
    final firstVisibleItemContent = elements[elementIndex];
    final topOffset = firstVisibleItem.itemLeadingEdge * height;

    // If the `firstVisibleItem.itemLeadingEdge` is greater than 0,
    // it indicates that the first item of `ChapterContent.elements` has not been scrolled past.
    // Therefore, we can directly notify the parent widget of the current position.
    if (firstVisibleItem.itemLeadingEdge > 0) {
      widget.onPositionChange!(startPosition);
      return;
    }

    if (firstVisibleItemContent is ImageContent) {
      widget.onPositionChange!(
        ReadPosition(
          elementIndex: elementIndex,
          elementTopOffset: topOffset,
        ),
      );
      return;
    }

    if (firstVisibleItemContent is TextContent) {
      final elementCharacterIndex = getFirstVisibleCharacterIndex(
        firstVisibleItemContent.text,
        style,
        width,
        topOffset.abs(),
      );
      widget.onPositionChange!(
        ReadPosition(
          elementIndex: elementIndex,
          elementTopOffset: topOffset,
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

import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/ui/screens/reader/chapter_paginator.dart';
import 'package:masiro/ui/widgets/cached_image.dart';

/// 左右翻页阅读。
///
/// 内容先用 [paginateChapter] 切成页，再交给 [PageView] 横向翻动；
/// 翻到首页/末页继续拖动时通过 [onBoundary] 通知外层切上一章/下一章。
class ChapterContentHorizontal extends StatefulWidget {
  final ChapterContent content;
  final EdgeInsets padding;
  final ReadPosition position;
  final ReaderDirection direction;
  final int fontSize;
  final ValueChanged<ReadPosition> onPositionChange;

  /// 翻过章节边界时回调：[next] 为 true 表示往后翻。
  final ValueChanged<bool> onBoundary;

  /// 页码变化（当前页从 0 开始，total 为总页数）。
  final void Function(int current, int total)? onPageChanged;

  /// 点击屏幕中间区域（用于呼出/隐藏顶栏底栏）。
  final VoidCallback? onCenterTap;

  const ChapterContentHorizontal({
    super.key,
    required this.content,
    required this.padding,
    required this.position,
    required this.direction,
    required this.fontSize,
    required this.onPositionChange,
    required this.onBoundary,
    this.onPageChanged,
    this.onCenterTap,
  });

  @override
  State<ChapterContentHorizontal> createState() =>
      ChapterContentHorizontalState();
}

class ChapterContentHorizontalState extends State<ChapterContentHorizontal> {
  PageController? _controller;
  List<ReaderPage> _pages = const [];
  Size? _lastSize;
  double _lastFontSize = 0;
  EdgeInsets? _lastPadding;
  int _currentPage = 0;

  /// 拖动进度条时跳到指定页。
  void seekToPage(int index) {
    final controller = _controller;
    if (controller == null || _pages.isEmpty) {
      return;
    }
    final target = index.clamp(0, _pages.length - 1);
    if ((controller.page ?? 0).round() == target) {
      return;
    }
    controller.animateToPage(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  /// 找到与保存位置最接近的那一页，保证切换方向/重新进入时不丢进度。
  int _pageForPosition(List<ReaderPage> pages) {
    final position = widget.position;
    for (var i = 0; i < pages.length; i++) {
      final anchor = pages[i].anchor;
      if (anchor.elementIndex == position.elementIndex && anchor.isImage) {
        return i;
      }
      if (anchor.elementIndex == position.elementIndex &&
          position.elementCharacterIndex != null &&
          position.elementCharacterIndex! >= anchor.start &&
          position.elementCharacterIndex! < anchor.end) {
        return i;
      }
    }
    final fallback = pages.indexWhere(
      (page) => page.anchor.elementIndex >= position.elementIndex,
    );
    return fallback < 0 ? 0 : fallback;
  }

  void _ensureController(List<ReaderPage> pages) {
    if (_controller != null) {
      return;
    }
    _currentPage = _pageForPosition(pages);
    _controller = PageController(initialPage: _currentPage);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onPageChanged?.call(_currentPage, pages.length);
    });
  }

  void _reportPosition(int index) {
    if (index < 0 || index >= _pages.length) {
      return;
    }
    _currentPage = index;
    final anchor = _pages[index].anchor;
    widget.onPositionChange(
      ReadPosition(
        elementIndex: anchor.elementIndex,
        elementTopOffset: 0,
        elementCharacterIndex: anchor.isImage ? null : anchor.start,
        articleCharacterIndex: anchor.isImage ? null : anchor.start,
      ),
    );
    widget.onPageChanged?.call(index, _pages.length);
  }

  bool _handleOverscroll(OverscrollNotification notification) {
    // 用当前页号判断边界，兼容「从右往左」的 reverse 排布。
    final page = _controller?.page ?? 0;
    if (page <= 0.01) {
      widget.onBoundary(false);
    } else if (page >= _pages.length - 1.01) {
      widget.onBoundary(true);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final padding = widget.padding;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        final style = DefaultTextStyle.of(context).style.copyWith(
          fontSize: widget.fontSize.toDouble(),
        );
        final contentWidth = size.width - padding.horizontal;
        final contentHeight = size.height - padding.vertical;

        if (_pages.isEmpty ||
            _lastSize != size ||
            _lastFontSize != widget.fontSize.toDouble() ||
            _lastPadding != padding) {
          _lastSize = size;
          _lastFontSize = widget.fontSize.toDouble();
          _lastPadding = padding;
          _pages = paginateChapter(
            elements: widget.content.elements,
            style: style,
            width: contentWidth,
            // 少算几像素，避免最后一行贴边被裁。
            height: contentHeight - 6,
          );
          if (_pages.isEmpty) {
            _pages = const [
              ReaderPage([
                PageFragment(elementIndex: 0, start: 0, end: 0, isImage: false),
              ]),
            ];
          }
          _controller?.dispose();
          _controller = null;
        }

        _ensureController(_pages);
        final controller = _controller!;

        return NotificationListener<OverscrollNotification>(
          onNotification: _handleOverscroll,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) =>
                _handleTap(details.localPosition, size.width),
            child: PageView.builder(
            controller: controller,
            reverse: widget.direction.isRightToLeft,
            itemCount: _pages.length,
            onPageChanged: _reportPosition,
            itemBuilder: (context, index) {
              return Padding(
                padding: padding,
                child: _buildPage(_pages[index], style),
              );
            },
            ),
          ),
        );
      },
    );
  }

  /// 点左侧 30% 上一页、右侧 30% 下一页，中间呼出/隐藏顶栏底栏。
  void _handleTap(Offset localPosition, double width) {
    final ratio = localPosition.dx / width;
    if (ratio < 0.3) {
      final controller = _controller;
      if (controller != null && (controller.page ?? 0) > 0.5) {
        controller.previousPage(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      } else {
        widget.onBoundary(false);
      }
      return;
    }
    if (ratio > 0.7) {
      final controller = _controller;
      if (controller != null &&
          (controller.page ?? 0) < _pages.length - 1.5) {
        controller.nextPage(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      } else {
        widget.onBoundary(true);
      }
      return;
    }
    widget.onCenterTap?.call();
  }

  Widget _buildPage(ReaderPage page, TextStyle style) {
    return ClipRect(
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final fragment in page.fragments)
          if (fragment.isImage)
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final element =
                      widget.content.elements[fragment.elementIndex];
                  if (element is! ImageContent) {
                    return const SizedBox.shrink();
                  }
                  return Center(
                    child: CachedImage(
                      url: element.src,
                      width: constraints.maxWidth,
                      height: constraints.maxHeight,
                      fit: BoxFit.contain,
                    ),
                  );
                },
              ),
            )
          else
            _buildText(fragment, style),
      ],
      ),
    );
  }

  Widget _buildText(PageFragment fragment, TextStyle style) {
    final element = widget.content.elements[fragment.elementIndex];
    if (element is! TextContent) {
      return const SizedBox.shrink();
    }
    final text = element.text.substring(
      fragment.start.clamp(0, element.text.length),
      fragment.end.clamp(0, element.text.length),
    );
    return Text(text, style: style);
  }
}

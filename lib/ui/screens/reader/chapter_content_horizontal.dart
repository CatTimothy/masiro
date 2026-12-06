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

  const ChapterContentHorizontal({
    super.key,
    required this.content,
    required this.padding,
    required this.position,
    required this.direction,
    required this.fontSize,
    required this.onPositionChange,
    required this.onBoundary,
  });

  @override
  State<ChapterContentHorizontal> createState() =>
      _ChapterContentHorizontalState();
}

class _ChapterContentHorizontalState extends State<ChapterContentHorizontal> {
  PageController? _controller;
  List<PageSlice> _pages = const [];
  int _initialPage = 0;
  Size? _lastSize;
  double _lastFontSize = 0;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  /// 找到与保存位置最接近的那一页，保证切换方向/重新进入时不丢进度。
  int _pageForPosition(List<PageSlice> pages) {
    final position = widget.position;
    for (var i = 0; i < pages.length; i++) {
      final page = pages[i];
      if (page.elementIndex == position.elementIndex &&
          !page.isImage &&
          position.elementCharacterIndex != null &&
          position.elementCharacterIndex! >= page.start &&
          position.elementCharacterIndex! < page.end) {
        return i;
      }
      if (page.elementIndex == position.elementIndex && page.isImage) {
        return i;
      }
    }
    // 没有精确命中时退回到元素所在的第一页。
    final fallback = pages.indexWhere(
      (page) => page.elementIndex >= position.elementIndex,
    );
    return fallback < 0 ? 0 : fallback;
  }

  void _ensureController(List<PageSlice> pages) {
    if (_controller != null) {
      return;
    }
    _initialPage = _pageForPosition(pages);
    _controller = PageController(initialPage: _initialPage);
  }

  void _reportPosition(int index) {
    if (index < 0 || index >= _pages.length) {
      return;
    }
    final page = _pages[index];
    widget.onPositionChange(
      ReadPosition(
        elementIndex: page.elementIndex,
        elementTopOffset: 0,
        elementCharacterIndex: page.isImage ? null : page.start,
        articleCharacterIndex: page.isImage ? null : page.start,
      ),
    );
  }

  bool _handleOverscroll(OverscrollNotification notification) {
    final position = notification.metrics;
    if (notification.overscroll < 0 &&
        position.pixels <= position.minScrollExtent + 0.5) {
      widget.onBoundary(false);
    } else if (notification.overscroll > 0 &&
        position.pixels >= position.maxScrollExtent - 0.5) {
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
            _lastFontSize != widget.fontSize.toDouble()) {
          _lastSize = size;
          _lastFontSize = widget.fontSize.toDouble();
          _pages = paginateChapter(
            elements: widget.content.elements,
            style: style,
            width: contentWidth,
            height: contentHeight,
          );
          if (_pages.isEmpty) {
            _pages = const [
              PageSlice(elementIndex: 0, start: 0, end: 0, isImage: false),
            ];
          }
          // 尺寸/字号变化后页数会变，控制器需要重建。
          _controller?.dispose();
          _controller = null;
        }

        _ensureController(_pages);
        final controller = _controller!;

        return NotificationListener<OverscrollNotification>(
          onNotification: _handleOverscroll,
          child: PageView.builder(
            controller: controller,
            reverse: widget.direction.isRightToLeft,
            itemCount: _pages.length,
            onPageChanged: _reportPosition,
            itemBuilder: (context, index) {
              final page = _pages[index];
              return Padding(
                padding: padding,
                child: LayoutBuilder(
                  builder: (context, pageConstraints) => _buildPageContent(
                    page,
                    style,
                    pageConstraints,
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildPageContent(
    PageSlice page,
    TextStyle style,
    BoxConstraints constraints,
  ) {
    final element = widget.content.elements[page.elementIndex];
    if (page.isImage && element is ImageContent) {
      return CachedImage(
        url: element.src,
        width: constraints.maxWidth,
        height: constraints.maxHeight,
        fit: BoxFit.contain,
      );
    }
    if (element is TextContent) {
      final text = element.text.substring(
        page.start.clamp(0, element.text.length),
        page.end.clamp(0, element.text.length),
      );
      return Align(
        alignment: Alignment.topLeft,
        child: Text(text, style: style),
      );
    }
    return const SizedBox.shrink();
  }
}

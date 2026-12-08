import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:logger/logger.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/render.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/screens/reader/chapter_paginator.dart';
import 'package:masiro/ui/screens/reader/ruby_text.dart';
import 'package:masiro/ui/widgets/cached_image.dart';

class ChapterContentHorizontal extends StatefulWidget {
  final ChapterContent content;
  final EdgeInsets padding;
  final ReadPosition position;
  final ReaderDirection direction;
  final int fontSize;
  final ValueChanged<ReadPosition> onPositionChange;
  final ValueChanged<bool> onBoundary;
  final void Function(int current, int total)? onPageChanged;

  /// 进入本章时直接落到最后一页。
  final bool openAtEnd;

  /// 是否显示原文段落之间的空行（阅读设置，默认隐藏）。
  final bool showOriginalBlank;

  /// 传入的 position 是否来自上下模式（视口中间那一行）：
  /// 为 true 时以它为中心排这一页，保证“中间那句话”落在页面中间。
  final bool centerOnPosition;

  /// 仅在切换阅读方向时递增，避免滚动/进度更新导致反复重置。
  final int restoreToken;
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
    this.openAtEnd = false,
    this.restoreToken = 0,
    this.showOriginalBlank = false,
    this.centerOnPosition = false,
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
  bool _switching = false;

  /// 重排（换字号/旋转屏幕）前记录的锚点：取原页面中间的内容，
  /// 重排后仍落在包含它的那一页，避免整页内容往后跳。
  ReadPosition? _pendingAnchor;

  /// 上次排版用的样式 / 内容宽度 / 页高：
  /// 重排前要用**旧**的参数去量旧页面，才能算准「中间那一行」。
  TextStyle? _lastStyle;
  double? _lastContentWidth;
  double? _lastPageHeight;
  DateTime? _lastBoundaryAt;

  @override
  void didUpdateWidget(covariant ChapterContentHorizontal oldWidget) {
    super.didUpdateWidget(oldWidget);
    // GlobalKey 会让 State 在章节切换时被复用：内容变了必须丢弃旧分页，
    // 否则会拿上一章的页片段去截取新章节的文本（RangeError / 灰块）。
    if (!identical(oldWidget.content, widget.content) ||
        oldWidget.openAtEnd != widget.openAtEnd ||
        oldWidget.showOriginalBlank != widget.showOriginalBlank ||
        oldWidget.restoreToken != widget.restoreToken) {
      // 只是排版变化（空白开关）：先记住当前页中间的内容，
      // 重排后仍以它为中心，不要整页往后跳。
      final layoutOnly = identical(oldWidget.content, widget.content) &&
          oldWidget.openAtEnd == widget.openAtEnd &&
          oldWidget.restoreToken == widget.restoreToken;
      final anchor =
              layoutOnly && _pages.isNotEmpty && _currentPage < _pages.length
          ? _middleOfPage(
              _pages[_currentPage],
              _lastStyle ?? DefaultTextStyle.of(context).style,
              _lastContentWidth ?? 0,
              _lastPageHeight ?? 0,
            )
          : null;
      _controller?.dispose();
      _controller = null;
      _pages = const [];
      _lastSize = null;
      _lastPadding = null;
      _lastFontSize = 0;
      _currentPage = 0;
      _switching = false;
      _pendingAnchor = anchor;
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  int get _itemCount => _pages.length;

  /// 拖动进度条时跳到指定页（传入的是内容页下标，从 0 开始）。
  void seekToPage(int index) {
    final controller = _controller;
    if (controller == null || _pages.isEmpty) {
      return;
    }
    final target = index.clamp(0, _pages.length - 1);
    if ((controller.page ?? 1).round() == target) {
      return;
    }
    controller.animateToPage(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  int _pageForPosition([ReadPosition? override]) {
    if (widget.openAtEnd && _pages.isNotEmpty) {
      return _pages.length - 1;
    }
    final position = override ?? widget.position;
    final targetElement = position.elementIndex;
    final targetChar = position.elementCharacterIndex ?? 0;

    // 一页可能跨越多个元素；用「页起点 <= 目标位置」选最后一页，
    // 否则目标正好落在某元素开头时会被错判到下一页。
    int? found;
    for (var i = 0; i < _pages.length; i++) {
      final anchor = _pages[i].anchor;
      final startsBefore = anchor.elementIndex < targetElement ||
          (anchor.elementIndex == targetElement && anchor.start <= targetChar);
      if (startsBefore) {
        found = i;
      } else {
        break;
      }
    }
    if (found != null) {
      getIt<Logger>().i(
        'reader-diag: page for position '
        'target=(e$targetElement,c$targetChar) page=$found '
        'anchor=(e${_pages[found].anchor.elementIndex},'
        'c${_pages[found].anchor.start}) '
        'next=${found + 1 < _pages.length ? '(e${_pages[found + 1].anchor.elementIndex},c${_pages[found + 1].anchor.start})' : '-'}',
      );
      return found;
    }
    // 目标在当前分页之前（例如章首位置），退回第一页。
    return 0;
  }

  /// 取一页「视觉中间」那一行的字符（按高度算，不是按片段数折中）。
  ///
  /// 换字号 / 旋转屏幕 / 切换空白开关后，用这个点做锚点重排，
  /// 中间那句话才会仍在页面中间。
  ReadPosition _middleOfPage(
    ReaderPage page,
    TextStyle style,
    double width,
    double pageHeight,
  ) {
    if (page.fragments.isEmpty || pageHeight <= 0) {
      return widget.position;
    }
    final half = pageHeight / 2;
    var acc = 0.0;
    for (final fragment in page.fragments) {
      final element = widget.content.elements[fragment.elementIndex];
      if (fragment.isImage) {
        if (acc + pageHeight >= half) {
          return ReadPosition(
            elementIndex: fragment.elementIndex,
            elementTopOffset: 0,
          );
        }
        acc += pageHeight;
        continue;
      }
      final span = chapterTextSpan(
        element,
        style,
        start: fragment.start,
        end: fragment.end,
      );
      final painter = TextPainter(
        text: span,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: width);
      final height = painter.height;
      if (acc + height >= half) {
        final dy = (half - acc).clamp(0.0, height);
        final offset = painter.getPositionForOffset(Offset(0, dy)).offset;
        final textLength = span.toPlainText().length;
        final charIndex =
            (fragment.start + offset).clamp(0, fragment.start + textLength);
        return ReadPosition(
          elementIndex: fragment.elementIndex,
          elementTopOffset: 0,
          elementCharacterIndex: charIndex,
        );
      }
      acc += height;
    }
    final last = page.fragments.last;
    return ReadPosition(
      elementIndex: last.elementIndex,
      elementTopOffset: 0,
      elementCharacterIndex: last.isImage ? null : last.start,
    );
  }

  void _ensureController() {
    if (_controller != null) {
      return;
    }
    final anchor = _pendingAnchor;
    _pendingAnchor = null;
    _currentPage = _pageForPosition(anchor);
    getIt<Logger>().i(
      'reader-diag: horizontal layout total=${_pages.length} '
      'anchor=${anchor == null ? '-' : '(e${anchor.elementIndex},c${anchor.elementCharacterIndex})'} '
      'page=$_currentPage '
      'first=(e${_pages.isEmpty ? '-' : _pages.first.anchor.elementIndex},'
      'c${_pages.isEmpty ? '-' : _pages.first.anchor.start})',
    );
    getIt<Logger>().i(
      'reader pages: total=${_pages.length} openAtEnd=${widget.openAtEnd} '
      'position(e=${widget.position.elementIndex}, '
      'c=${widget.position.elementCharacterIndex}) -> page=$_currentPage',
    );
    _controller = PageController(initialPage: _currentPage);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onPageChanged?.call(_currentPage, _pages.length);
    });
  }

  void _onPageChanged(int index) {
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

  void _handleBoundary(bool next) {
    if (_switching) {
      return;
    }
    final now = DateTime.now();
    if (_lastBoundaryAt != null &&
        now.difference(_lastBoundaryAt!).inMilliseconds < 800) {
      return;
    }
    _lastBoundaryAt = now;
    _switching = true;
    widget.onBoundary(next);
    // 没有哨兵页：界面先停在当前页，等新章节内容回来后由 didUpdateWidget 重建。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _switching = false;
    });
  }

  /// 音量键翻页：与点按左右区域的行为一致。
  void turnPage(bool next) {
    final controller = _controller;
    if (controller == null) {
      return;
    }
    final page = controller.page ?? 0;
    if (next) {
      if (page < _pages.length - 1.5) {
        controller.nextPage(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      } else {
        _handleBoundary(true);
      }
    } else {
      if (page > 0.5) {
        controller.previousPage(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      } else {
        _handleBoundary(false);
      }
    }
  }

  void _handleTap(Offset localPosition, double width) {
    final ratio = localPosition.dx / width;
    final controller = _controller;
    if (controller == null) {
      return;
    }
    if (ratio < 0.3) {
      final page = controller.page ?? 0;
      if (page > 0.5) {
        controller.previousPage(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      } else {
        _handleBoundary(false);
      }
      return;
    }
    if (ratio > 0.7) {
      final page = controller.page ?? 0;
      if (page < _pages.length - 1.5) {
        controller.nextPage(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      } else {
        _handleBoundary(true);
      }
      return;
    }
    widget.onCenterTap?.call();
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
        // 首行上方的注音要画在文字上方：留一条等高的空隙（分页高度同步扣掉），
        // 否则第一行的注音会被 ClipRect 裁掉。
        final rubyInset = style.fontSize! * 0.7;
        final contentHeight = size.height - padding.vertical - rubyInset;

        if (_pages.isEmpty ||
            _lastSize != size ||
            _lastFontSize != widget.fontSize.toDouble() ||
            _lastPadding != padding) {
          // 旧页面是按**上一次**的样式/宽度/页高排的，必须用旧参数去量，
          // 否则旋转（宽高都变）时算出来的「中间那一行」是错的。
          final anchor = _pages.isNotEmpty && _currentPage < _pages.length
              ? _middleOfPage(
                  _pages[_currentPage],
                  _lastStyle ?? style,
                  _lastContentWidth ?? contentWidth,
                  _lastPageHeight ?? contentHeight - 28,
                )
              : (_pendingAnchor ??
                  (widget.centerOnPosition ? widget.position : null));
          _lastStyle = style;
          _lastContentWidth = contentWidth;
          _lastPageHeight = contentHeight - 28;
          _lastSize = size;
          _lastFontSize = widget.fontSize.toDouble();
          _lastPadding = padding;
          _pages = paginateChapter(
            elements: widget.content.elements,
            style: style,
            width: contentWidth,
            height: contentHeight - 28,
            includeBlankText: widget.showOriginalBlank,
            centerOn: anchor == null
                ? null
                : (
                    elementIndex: anchor.elementIndex,
                    charIndex: anchor.elementCharacterIndex ?? 0,
                  ),
          );
          _pendingAnchor = anchor;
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

        _ensureController();
        final controller = _controller!;

        return NotificationListener<OverscrollNotification>(
          // 滑到首/末页继续拖动 → 切上一章/下一章（符合直觉）。
          onNotification: (notification) {
            final page = controller.page ?? 0;
            if (page <= 0.01) {
              _handleBoundary(false);
            } else if (page >= _pages.length - 1.01) {
              _handleBoundary(true);
            }
            return false;
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) => _handleTap(details.localPosition, size.width),
            child: PageView.builder(
            controller: controller,
            reverse: widget.direction.isRightToLeft,
            itemCount: _itemCount,
            onPageChanged: _onPageChanged,
            itemBuilder: (context, index) {
              final page = _pages[index];
              return Padding(
                padding: padding,
                child: _buildPage(page, style, rubyInset),
              );
            },
            ),
          ),
        );
      },
    );
  }

  Widget _buildPage(ReaderPage page, TextStyle style, double topInset) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final imageFragments =
            page.fragments.where((fragment) => fragment.isImage).toList();
        if (imageFragments.length == 1 && page.fragments.length == 1) {
          final element = widget.content.elements[imageFragments.first
              .elementIndex];
          if (element is ImageContent) {
            // 与上下模式一致：点图片进全屏查看器。
            return GestureDetector(
              onTap: () => context.push(
                RoutePath.imageViewer,
                extra: {'url': element.src},
              ),
              child: CachedImage(
                url: element.src,
                width: constraints.maxWidth,
                height: constraints.maxHeight,
                fit: BoxFit.contain,
              ),
            );
          }
        }
        return ClipRect(
          child: Padding(
            padding: EdgeInsets.only(top: topInset),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final fragment in page.fragments)
                  _buildText(fragment, style),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildText(PageFragment fragment, TextStyle style) {
    final element = widget.content.elements[fragment.elementIndex];
    // 标题块整段渲染（字号层级由 chapterHeadingStyle 决定）。
    if (element is HeadingContent) {
      return Padding(
        padding: EdgeInsets.only(bottom: chapterHeadingGap(style)),
        child: Text(
          element.text,
          style: chapterHeadingStyle(style, element.level),
        ),
      );
    }
    if (element is! TextContent) {
      return const SizedBox.shrink();
    }
    final start = fragment.start.clamp(0, element.text.length);
    final end = fragment.end.clamp(start, element.text.length);
    return RubyText(
      span: chapterTextSpan(element, style, start: start, end: end),
      rubies: rubyRunsFor(element, start: start, end: end),
      noteStyle: rubyNoteStyle(style),
      baseFontSize: style.fontSize ?? 16,
    );
  }
}
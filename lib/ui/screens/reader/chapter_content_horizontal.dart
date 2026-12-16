import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:logger/logger.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/debug_tools.dart';
import 'package:masiro/misc/reader_font.dart';
import 'package:masiro/misc/reader_paper.dart';
import 'package:masiro/misc/render.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/screens/reader/chapter_paginator.dart';
import 'package:masiro/ui/screens/reader/page_edge_shadow.dart';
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

  /// 翻页动画：默认 / 覆盖 / 仿真 / 平移。
  final ReaderPageTurn pageTurn;

  /// 页面自带的顶栏（创建/更新时间）与底栏（章节名/页码/时间）。
  /// 所有动画里都跟着页面一起移动，不是固定在屏幕上的覆盖层。
  final Widget? pageTopBar;
  /// 底栏随页不同（要显示该页页码），用 builder 传入页号。
  final Widget Function(int index, int total)? pageBottomBarBuilder;

  /// 外层安全区（SafeArea 之前的值）：页面内部拿到的是 0，
  /// 翻页时要靠它把不透明背景对齐到整屏。
  final EdgeInsets pageSafeInsets;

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
    this.pageTurn = ReaderPageTurn.none,
    this.pageTopBar,
    this.pageBottomBarBuilder,
    this.pageSafeInsets = EdgeInsets.zero,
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
  String? _lastFontFamily;
  EdgeInsets? _lastPadding;
  int _currentPage = 0;
  bool _switching = false;

  /// 重排（换字号/旋转屏幕）前记录的锚点：取原页面中间的内容，
  /// 重排后仍落在包含它的那一页，避免整页内容往后跳。
  ReadPosition? _pendingAnchor;

  /// 用户当前停留位置的锚点：只有用户翻页/重新进入章节时才更新，
  /// 旋转来回（没翻页）都复用它，保证转回原方向回到原来的页。
  ReadPosition? _stableAnchor;
  bool _suppressStableAnchor = false;

  /// 当前页「居中排版用的锚点」。在用户翻页前，方向切换要复用它，
  /// 否则每次切回左右都会把页面首行当锚点，内容一轮轮往前漂。
  ReadPosition? _pageCenterAnchor;
  int? _pageCenterAnchorIndex;

  /// 上次排版时的「显示原文空白」开关（变化时重新分页）。
  bool? _lastShowBlank;
  DateTime? _lastBoundaryAt;

  int get _fontSize => readerFontSizeNotifier.value ?? widget.fontSize;

  void _onFontFamilyChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onFontSizeNotifier() {
    if (!mounted) {
      return;
    }
    // 换字号后原地重排会在「非首页」时把第 1 页排坏（字超出/半页空白）。
    // 这里直接丢弃分页状态，等同「退出重进」的重新排版。
    // 以「调节前当前页的第一句话」为锚点，重排后让它仍落在新页上
    final keep = _pages.isNotEmpty && _currentPage < _pages.length
        ? _firstOfPage(_pages[_currentPage])
        : _pendingAnchor;
    setState(() {
      _pendingAnchor = keep;
      _pageCenterAnchor = null;
      _pageCenterAnchorIndex = null;
      _pages = const [];
      _controller?.dispose();
      _controller = null;
      _lastSize = null;
      _lastFontSize = 0;
      _lastPadding = null;
      _lastShowBlank = null;
    });
  }

  @override
  void initState() {
    super.initState();
    readerFontSizeNotifier.addListener(_onFontSizeNotifier);
    readerFontFamilyNotifier.addListener(_onFontFamilyChanged);
  }

  @override
  void didUpdateWidget(covariant ChapterContentHorizontal oldWidget) {
    super.didUpdateWidget(oldWidget);
    // GlobalKey 会让 State 在章节切换时被复用：内容变了必须丢弃旧分页，
    // 否则会拿上一章的页片段去截取新章节的文本（RangeError / 灰块）。
    if (!identical(oldWidget.content, widget.content) ||
        oldWidget.openAtEnd != widget.openAtEnd ||
        oldWidget.restoreToken != widget.restoreToken) {
      _controller?.dispose();
      _controller = null;
      _pages = const [];
      _lastSize = null;
      _lastPadding = null;
      _lastFontSize = 0;
      _currentPage = 0;
      _switching = false;
      _pendingAnchor = null;
      _stableAnchor = null;
    }
  }

  @override
  void dispose() {
    readerFontSizeNotifier.removeListener(_onFontSizeNotifier);
    readerFontFamilyNotifier.removeListener(_onFontFamilyChanged);
    _controller?.removeListener(_updateTurnEdge);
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

  /// 取一页的第一行（页面锚点）：重排后用它保证页首那句话不变。
  /// 当前页的页首位置（方向切换时用这个当锚点，避免用到别处遗留的旧位置）。
  ReadPosition? currentPagePosition() {
    if (_pages.isEmpty || _currentPage >= _pages.length) {
      return null;
    }
    // 没翻页且在「居中排版」页上：返回排版时用的锚点，
    // 保证左右↔上下来回切时锚点内容不变。
    final center = _pageCenterAnchor;
    if (center != null && _pageCenterAnchorIndex == _currentPage) {
      return center;
    }
    return _firstOfPage(_pages[_currentPage]);
  }

  ReadPosition _firstOfPage(ReaderPage page) {
    if (page.fragments.isEmpty) {
      return widget.position;
    }
    final fragment = page.fragments.first;
    return ReadPosition(
      elementIndex: fragment.elementIndex,
      elementTopOffset: 0,
      elementCharacterIndex: fragment.isImage ? null : fragment.start,
    );
  }

  void _updateTurnEdge() {
    final controller = _controller;
    final mode = readerPageTurnNotifier.value;
    if (controller == null ||
        !controller.hasClients ||
        mode == ReaderPageTurn.none) {
      if (turnEdgeNotifier.value.alpha != 0) {
        turnEdgeNotifier.value = TurnEdge.none;
      }
      return;
    }
    final page = controller.page ?? 0;
    final frac = (page - page.floorToDouble()).clamp(0.0, 1.0);
    final alpha = (frac < 0.5 ? frac : 1 - frac) * 2;
    // 两个方向各自一份数据，互不影响：
    // 从左往右（LTR）：阴影右深左浅，后翻时从右往左移动（原本行为，未改）
    // 从右往左（RTL）：镜像——左深右浅，后翻时从左往右移动
    final rtl = widget.direction.isRightToLeft;
    final edgeX = rtl ? frac * _lastWidth : (1 - frac) * _lastWidth;
    final TurnEdge next;
    if (mode == ReaderPageTurn.translate) {
      // 平移：两页贴在一起，在接缝处画阴影
      next = TurnEdge(alpha: alpha, edgeX: edgeX, side: TurnEdgeSide.seam);
    } else {
      next = TurnEdge(
        alpha: alpha,
        edgeX: edgeX,
        side: rtl ? TurnEdgeSide.right : TurnEdgeSide.left,
      );
    }
    if ((next.alpha - turnEdgeNotifier.value.alpha).abs() > 0.01 ||
        (next.edgeX ?? -1) != (turnEdgeNotifier.value.edgeX ?? -1) ||
        next.side != turnEdgeNotifier.value.side) {
      turnEdgeNotifier.value = next;
    }
  }

  void _ensureController() {
    if (_controller != null) {
      return;
    }
    final anchor = _pendingAnchor;
    _pendingAnchor = null;
    _currentPage = _pageForPosition(anchor);
    var headText = '-';
    if (_pages.isNotEmpty) {
      final head = _pages[_currentPage].fragments.first;
      final element = widget.content.elements[head.elementIndex];
      if (element is TextContent) {
        final start = head.start.clamp(0, element.text.length);
        final end = (start + 12).clamp(start, element.text.length);
        headText = element.text.substring(start, end);
      } else {
        headText = '<image/heading>';
      }
    }
    getIt<Logger>().i(
      'reader-diag: horizontal layout total=${_pages.length} '
      'anchor=${anchor == null ? '-' : '(e${anchor.elementIndex},c${anchor.elementCharacterIndex})'} '
      'page=$_currentPage '
      'first=(e${_pages.isEmpty ? '-' : _pages.first.anchor.elementIndex},'
      'c${_pages.isEmpty ? '-' : _pages.first.anchor.start}) '
      'headText=$headText',
    );
    getIt<Logger>().i(
      'reader pages: total=${_pages.length} openAtEnd=${widget.openAtEnd} '
      'position(e=${widget.position.elementIndex}, '
      'c=${widget.position.elementCharacterIndex}) -> page=$_currentPage',
    );
    if (showDebugTools) {
      _dumpPageFragments();
    }
    if (_pageCenterAnchor != null) {
      _pageCenterAnchorIndex = _currentPage;
    }
    _controller = PageController(initialPage: _currentPage);
    // 翻页时更新整屏页边阴影（由控制器驱动，不依赖某一页是否被构建）
    _controller!.addListener(_updateTurnEdge);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 旋转/重排后 PageView 可能还停在旧页号，强制对齐到算出来的那一页。
      final controller = _controller;
      if (controller != null && controller.hasClients) {
        final shown = (controller.page ?? 0).round();
        if (shown != _currentPage) {
          getIt<Logger>().i(
            'reader-diag: page fix shown=$shown -> $_currentPage',
          );
          _suppressStableAnchor = true;
          controller.jumpToPage(_currentPage);
        }
      }
      widget.onPageChanged?.call(_currentPage, _pages.length);
    });
  }

  /// 调试：把每页的片段（元素号 + 起止字符）写进日志，定位「整段消失」。
  void _dumpPageFragments() {
    final logger = getIt<Logger>();
    for (var i = 0; i < _pages.length; i++) {
      final fragments = _pages[i].fragments
          .map((f) => 'e${f.elementIndex}[${f.start},${f.end}]')
          .join(' ');
      logger.i('reader-page[$i] $fragments');
    }
  }

  void _onPageChanged(int index) {
    if (index < 0 || index >= _pages.length) {
      return;
    }
    final previousPage = _currentPage;
    _currentPage = index;
    // 用户翻页了：锚点改为这一页的首句（旋转时以它为基准）。
    // 重排后的自动跳页不算用户翻页，不能覆盖锚点。
    if (!_suppressStableAnchor && index != previousPage) {
      _stableAnchor = _firstOfPage(_pages[index]);
    }
    // 清理「居中锚点」，之后按页首算位置。
    if (_pageCenterAnchorIndex != null && _pageCenterAnchorIndex != index) {
      _pageCenterAnchor = null;
      _pageCenterAnchorIndex = null;
    }
    final anchor = _pages[index].anchor;
    getIt<Logger>().i(
      'reader-diag: page changed index=$index/${_pages.length} '
      'anchor=(e${anchor.elementIndex},c${anchor.start})',
    );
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
    _suppressStableAnchor = false;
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

  static const double _pullThreshold = 80;

  ReaderPageTurn? _loggedPageTurn;

  /// 章节边界拉动（下拉刷新型）：累计越界距离与方向。
  double _pullOverscroll = 0;
  bool _pullNext = false;
  bool _pullPending = false;

  double _lastWidth = 0;
  String _lastLayoutLog = '';

  /// 牛皮纸图案（已解码）：翻页时用它把「纸面」画到页上。

  @override
  Widget build(BuildContext context) {
    if (showDebugTools && _loggedPageTurn != widget.pageTurn) {
      _loggedPageTurn = widget.pageTurn;
      getIt<Logger>().i(
        'page-turn: mode=${widget.pageTurn.name} pages=${_pages.length}',
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        _lastWidth = size.width;
        // 安全区（状态栏/横屏左右挖孔/底部导航）+ 底栏留白，全部计入排版尺寸，
        // 否则正文行宽/行数按整屏算，字会压进安全区或压到底栏。
        // 安全区直接在这里读：阅读页那边的 MediaQuery 在旋转瞬间可能还是旧方向
        final mqHere = MediaQuery.of(context);
        final landHere = mqHere.orientation == Orientation.landscape;
        final vpHere = mqHere.viewPadding;
        var safeL = vpHere.left;
        var safeR = vpHere.right;
        if (landHere &&
            Platform.isAndroid &&
            safeL <= 0 &&
            safeR <= 0) {
          // 安卓横屏系统不报左右安全区时的兜底；鸿蒙没有挖孔 API，不能凭空加
          safeL = 32;
          safeR = 32;
        }
        final safe = EdgeInsets.fromLTRB(
          safeL,
          vpHere.top,
          safeR,
          vpHere.bottom,
        );
        // 横屏一律左右留 16（即使系统报的安全区为 0）
        final landscape =
            MediaQuery.orientationOf(context) == Orientation.landscape;
        final sideGutter = landscape ? 16.0 : 0.0;
        final padding = EdgeInsets.fromLTRB(
          widget.padding.left + safe.left + sideGutter,
          widget.padding.top + safe.top,
          widget.padding.right + safe.right + sideGutter,
          widget.padding.bottom + safe.bottom,
        );
        if (showDebugTools && getIt.isRegistered<Logger>()) {
          final sig = '${padding.left.toStringAsFixed(1)}/'
              '${padding.right.toStringAsFixed(1)}/'
              '${padding.top.toStringAsFixed(1)}/'
              '${padding.bottom.toStringAsFixed(1)}/'
              '${sideGutter.toStringAsFixed(1)}/$landscape';
          if (sig != _lastLayoutLog) {
            _lastLayoutLog = sig;
            getIt<Logger>().i(
              'reader-layout: pad=$sig widths=${size.width.toStringAsFixed(1)} '
              'x ${size.height.toStringAsFixed(1)} '
              'margins=${widget.padding.left.toStringAsFixed(1)}/'
              '${widget.padding.right.toStringAsFixed(1)}',
            );
          }
        }
        final style = DefaultTextStyle.of(context).style.copyWith(
          fontSize: _fontSize.toDouble(),
          fontFamily: activeReaderFontFamily,
        );
        // 列宽取整：可用宽度裁到整数个汉字，零头左右平分 → 满行左右边界对齐。
        final column = cjkColumn(style, size.width - padding.horizontal);
        final contentWidth = column.width;
        final paperPadding = EdgeInsets.only(
          left: padding.left + column.inset,
          right: padding.right + column.inset,
          top: padding.top,
          bottom: padding.bottom,
        );
        // 首行上方的注音要画在文字上方：留一条等高的空隙（分页高度同步扣掉），
        // 否则第一行的注音会被 ClipRect 裁掉。
        final rubyInset = style.fontSize! * 0.7;
        final contentHeight = size.height - padding.vertical - rubyInset;

        if (_pages.isEmpty ||
            _lastSize != size ||
            _lastFontSize != _fontSize.toDouble() ||
            _lastFontFamily != activeReaderFontFamily ||
            _lastShowBlank != widget.showOriginalBlank ||
            _lastPadding != padding) {
          // 旋转 / 换字号 / 切换空白开关：以「当前页第一行」为锚点重排，
          // 保证新页的第一句话跟旧页相同（羊皮纸阅读器的做法）。
          final layoutAnchor =
              _pages.isNotEmpty && _currentPage < _pages.length
                  ? _firstOfPage(_pages[_currentPage])
                  : null;
          // 用户没翻页时，旋转来回都用同一个锚点：
          // 否则竖→横把锚点换成「横屏那一页的首句」，再转回竖屏就漂到别的页。
          final anchor =
              _pendingAnchor ??
              _stableAnchor ??
              layoutAnchor ??
              (widget.centerOnPosition ? widget.position : null);
          if (_pendingAnchor != null) {
            _stableAnchor = _pendingAnchor;
          }
          final jumpAnchor = anchor;
          _pageCenterAnchor = widget.centerOnPosition ? anchor : null;
          _pageCenterAnchorIndex = null;
          _lastShowBlank = widget.showOriginalBlank;
          _lastSize = size;
          _lastFontSize = _fontSize.toDouble();
          _lastFontFamily = activeReaderFontFamily;
          _lastPadding = padding;
          _pages = paginateChapter(
            elements: widget.content.elements,
            style: style,
            width: contentWidth,
            height: contentHeight - 28,
            includeBlankText: widget.showOriginalBlank,
            alignToStart: false,
            centerOn: null,
          );
          _pendingAnchor = jumpAnchor;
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

        return NotificationListener<ScrollNotification>(
          // 用户真实拖动时解除锚点抑制；滑到首/末页继续拖动 → 切上一章/下一章
          onNotification: (notification) {
            if (notification is ScrollStartNotification &&
                notification.dragDetails != null) {
              _suppressStableAnchor = false;
            }
            if (notification is OverscrollNotification) {
              // 带符号累计越界量：往回拉会减少进度，可随时取消
              final raw = notification.overscroll;
              if (raw != 0) {
                if (!_pullPending) {
                  if (raw.abs() < 0.5) {
                    // ignore tiny jitter
                  } else {
                    _pullPending = true;
                    _pullNext = raw > 0;
                    _pullOverscroll = 0;
                  }
                }
                if (_pullPending) {
                  // raw>0 表示拖过末端（进入下一章），<0 表示拖过开头（上一章）
                  final sameDir = (raw > 0) == _pullNext;
                  _pullOverscroll = sameDir
                      ? (_pullOverscroll + raw.abs()).clamp(0.0, 200.0)
                      : (_pullOverscroll - raw.abs()).clamp(0.0, 200.0);
                  if (_pullOverscroll <= 0) {
                    _pullPending = false;
                  }
                  if (mounted) {
                    setState(() {});
                  }
                }
              }
            }
            if (notification is ScrollEndNotification && _pullPending) {
              final go = _pullOverscroll >= _pullThreshold;
              final next = _pullNext;
              setState(() {
                _pullPending = false;
                _pullOverscroll = 0;
              });
              if (go) {
                _handleBoundary(next);
              }
            }
            return false;
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) => _handleTap(details.localPosition, size.width),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Transform.translate(
                  offset: Offset(
                    _pullPending
                        ? (_pullNext ? -_pullOverscroll : _pullOverscroll)
                        : 0,
                    0,
                  ),
                  child: PageView.builder(
            clipBehavior: Clip.none,
            controller: controller,
            reverse: widget.direction.isRightToLeft,
            itemCount: _itemCount,
            onPageChanged: _onPageChanged,
            itemBuilder: (context, index) {
              final page = _pages[index];
              // 页面占满整屏（外层不再裁 SafeArea），安全区留白放在页面里
              final body = Padding(
                padding: paperPadding,
                child: _buildPage(page, style, rubyInset),
              );
              // 顶/底栏属于页面本身：所有动画都随页面移动
              final content = widget.pageTopBar == null &&
                      widget.pageBottomBarBuilder == null
                  ? body
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        body,
                        if (widget.pageTopBar != null)
                          Positioned(
                            left: 0,
                            right: 0,
                            top: safe.top,
                            child: widget.pageTopBar!,
                          ),
                        if (widget.pageBottomBarBuilder != null)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: safe.bottom,
                            child: widget.pageBottomBarBuilder!(
                              index,
                              _pages.length,
                            ),
                          ),
                      ],
                    );
              return _TurnAnimatedPage(
                controller: controller,
                index: index,
                width: size.width,
                rtl: widget.direction.isRightToLeft,
                pageTurn: widget.pageTurn,
                safeInsets: safe,
                child: content,
              );
            },
            ),
                ),
                if (_pullPending)
                  Positioned(
                    left: _pullNext ? null : 12,
                    right: _pullNext ? 12 : null,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: _ChapterPullHint(
                        progress: (_pullOverscroll / _pullThreshold)
                            .clamp(0.0, 1.0),
                        next: _pullNext,
                      ),
                    ),
                  ),
              ],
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

/// 诊断用：上一次记录过的 delta，避免每帧刷日志。
double _lastTurnDelta = -9;

/// 左右翻页动画：只改变「页」的视觉，不改分页结果。
///
/// 注意：页面本身是透明的（背景由 ReaderBackground 统一绘制），
/// 所以动画过程中两页会重叠成「字叠字」。因此翻页时给每页铺一层纸张色，
/// 动画结束再恢复透明；不能用 BoxShadow，否则会在透明页上留下黑色阴影。
class _TurnAnimatedPage extends StatelessWidget {
  final PageController controller;
  final int index;
  final double width;
  final bool rtl;
  final ReaderPageTurn pageTurn;
  final EdgeInsets safeInsets;

  final Widget child;

  const _TurnAnimatedPage({
    required this.controller,
    required this.index,
    required this.width,
    required this.rtl,
    required this.pageTurn,
    required this.safeInsets,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ReaderPageTurn>(
      valueListenable: readerPageTurnNotifier,
      builder: (context, mode, _) => _buildWithMode(context, mode),
    );
  }

  Widget _buildWithMode(BuildContext context, ReaderPageTurn mode) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final page = controller.hasClients ? (controller.page ?? 0) : 0;
        // >0：这一页在当前位置左侧（已经翻过去）
        final delta = (page - index).toDouble().clamp(-1.0, 1.0);
        if (showDebugTools && (delta - _lastTurnDelta).abs() > 0.3) {
          _lastTurnDelta = delta;
          getIt<Logger>().i(
            'page-turn: apply mode=${mode.name} '
            'page=${page.toStringAsFixed(2)} index=$index delta='
            '${delta.toStringAsFixed(2)}',
          );
        }
        final Widget content = child ?? const SizedBox.shrink();
        // 不透明页 = 把「整屏背景」按这一页在屏幕上的位置平移过来，
        // 这样模糊/灰度/留白/裁切方式都和真实背景一致，
        // 也自然覆盖到状态栏、时间栏、底部信息栏。
        final mq = MediaQuery.of(context);
        final safe = safeInsets;
        // RTL 时页面位移方向与 LTR 相反，背景也要跟着反，否则背景和文字不同步
        final pageLeft =
            (rtl ? (page - index) : (index - page)) * width;
        // 背景层横向裁在页面内（这样上一页文字不会整屏被盖掉），
        // 纵向放开到整屏（状态栏/底部安全区也铺上）。
        final Widget opaque = ClipRect(
          clipper: _PageBgClipper(
            top: safe.top,
            bottom: safe.bottom,
            left: safe.left,
            right: safe.right,
          ),
          child: Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: -pageLeft,
                top: 0,
                width: mq.size.width,
                height: mq.size.height,
                child: ReaderBackground(
                  paper: ReaderPaper.load(),
                  fill: false,
                ),
              ),
              content,
            ],
          ),
        );
        // RTL 时把左右全部镜像；LTR 时 s=1，行为与原来一致
        final double s = rtl ? -1.0 : 1.0;
        switch (mode) {
          case ReaderPageTurn.cover:
            // 不透明覆盖：新页画上纸面图案，盖在旧页上
            if (delta > 0) {
              return Transform.translate(
                offset: Offset(s * delta * width, 0),
                child: content,
              );
            }
            return opaque;
          case ReaderPageTurn.coverFade:
            // 覆盖（透明）：旧页随进度淡出，新页滑入
            if (delta > 0) {
              final fade = (1 - (delta - 0.15) / 0.7).clamp(0.0, 1.0);
              return Transform.translate(
                offset: Offset(s * delta * width, 0),
                child: Opacity(opacity: fade, child: content),
              );
            }
            return content;
          case ReaderPageTurn.curl:
            if (delta <= 0) {
              // 新页：跟着滑动
              return opaque;
            }
            // 旧页：像纸一样从右往左掀起来
            final t = delta.clamp(0.0, 1.0);
            final matrix = Matrix4.identity()
              ..setEntry(3, 2, 0.0016)
              ..rotateY(-s * t * 1.45);
            return Transform(
              alignment: rtl ? Alignment.centerRight : Alignment.centerLeft,
              transform: matrix,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  opaque,
                  // 掀起时纸面的明暗变化
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                            Colors.black.withValues(alpha: 0.28 * t),
                            Colors.black.withValues(alpha: 0.02 * t),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          case ReaderPageTurn.translate:
            if (delta > 0) {
              final fade = (1 - (delta - 0.15) / 0.7).clamp(0.0, 1.0);
              return Opacity(opacity: fade, child: opaque);
            }
            return opaque;
          case ReaderPageTurn.none:
            return content;
        }
      },
      child: child,
    );
  }
}


/// 翻页页面背景的裁切范围：横向保持页面宽度，纵向扩到整屏（含上下安全区）。
class _PageBgClipper extends CustomClipper<Rect> {
  final double top;
  final double bottom;
  final double left;
  final double right;

  const _PageBgClipper({
    required this.top,
    required this.bottom,
    required this.left,
    required this.right,
  });

  @override
  Rect getClip(Size size) {
    // 四边都放开到外层安全区：横屏左右挖孔/系统栏那条也铺上
    return Rect.fromLTRB(
      -left,
      -top,
      size.width + right,
      size.height + bottom,
    );
  }

  @override
  bool shouldReclip(_PageBgClipper oldClipper) {
    return oldClipper.top != top ||
        oldClipper.bottom != bottom ||
        oldClipper.left != left ||
        oldClipper.right != right;
  }
}


/// 章节边界拉动提示（仿收藏页下拉刷新：箭头 + 主文案 + 副文案）。
class _ChapterPullHint extends StatelessWidget {
  final double progress;
  final bool next;

  const _ChapterPullHint({required this.progress, required this.next});

  @override
  Widget build(BuildContext context) {
    final ready = progress >= 1.0;
    return IgnorePointer(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            next
                ? (ready
                    ? Icons.arrow_back_rounded
                    : Icons.arrow_back_rounded)
                : Icons.arrow_forward_rounded,
            size: 28,
            color: Theme.of(context).colorScheme.onSurface,
          ),
          const SizedBox(width: 12),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ready
                    ? (next ? '松开进入下一章' : '松开进入上一章')
                    : (next ? '下拉进入下一章' : '下拉进入上一章'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                next ? '松手后进入下一章' : '松手后进入上一章',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.6),
                    ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'package:logger/logger.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/debug_tools.dart';
import 'package:masiro/misc/line_step.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/reader_font.dart';
import 'package:masiro/misc/reader_paper.dart';
import 'package:masiro/misc/render.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/tts/tts_content.dart';
import 'package:masiro/ui/screens/reader/boundary_pull.dart';
import 'package:masiro/ui/screens/reader/chapter_paginator.dart';
import 'package:masiro/ui/screens/reader/corner_peel.dart';
import 'package:masiro/ui/screens/reader/page_edge_shadow.dart';
import 'package:masiro/ui/screens/reader/reader_image_gesture.dart';
import 'package:masiro/ui/screens/reader/ruby_text.dart';
import 'package:masiro/ui/screens/reader/vertical_text.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

/// 直排时给页面顶栏、底栏各留的高度。
const double _verticalBarInset = 24;

class ChapterContentHorizontal extends StatefulWidget {
  final ChapterContent content;
  final EdgeInsets padding;
  final ReadPosition position;
  final ReaderDirection direction;
  final int fontSize;

  /// 行高（字号的倍数）。
  final double lineHeight;
  final ValueChanged<ReadPosition> onPositionChange;

  /// 请求切到相邻章；返回 false 表示没有切（没有相邻章、关闭自动翻章等）。
  final bool Function(bool next) onBoundary;
  final void Function(int current, int total)? onPageChanged;

  /// Called only after a real page change (not layout/initial alignment).
  final void Function(int current, int total)? onPageSettled;

  /// 当前是否真的能切到上一章/下一章（没有相邻章或关闭自动翻章时为 false）。
  final bool Function(bool next)? canSwitchChapter;

  /// 进入本章时直接落到最后一页。
  final bool openAtEnd;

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

  /// 用户手动翻页/拖页（不是 TTS 自动翻页）。
  final VoidCallback? onUserBrowse;

  /// 当前是否有文内搜索高亮。有高亮时点击正文先清除高亮；左右区域仍翻页，
  /// 中间区域只清除，不呼出 HUD。
  final bool searchHighlightActive;
  final VoidCallback? onSearchHighlightTap;

  /// 传入的 position 是否来自上下模式（视口中间那一行）：
  /// 为 true 时以它为中心排这一页，保证“中间那句话”落在页面中间。
  final bool centerOnPosition;

  /// 仅在切换阅读方向时递增，避免滚动/进度更新导致反复重置。
  final int restoreToken;
  final VoidCallback? onCenterTap;

  /// 长按图片时回调（单击留给翻页/切换顶栏底栏）；宿主决定打开哪种查看器。
  final ValueChanged<String>? onImageLongPress;

  /// 长按图片全屏查看；关闭后单击图片直接全屏查看。

  /// 翻页动画：默认 / 覆盖 / 景深 / 仿真 / 平移。
  final ReaderPageTurn pageTurn;

  /// 页面自带的顶栏（创建/更新时间）与底栏（章节名/页码/时间）。
  /// 所有动画里都跟着页面一起移动，不是固定在屏幕上的覆盖层。
  final Widget? pageTopBar;
  /// 底栏随页不同（要显示该页页码），用 builder 传入页号。
  final Widget Function(int index, int total)? pageBottomBarBuilder;

  /// 外层安全区（SafeArea 之前的值）：页面内部拿到的是 0，
  /// 翻页时要靠它把不透明背景对齐到整屏。
  final EdgeInsets pageSafeInsets;

  /// 文字直排：列的顺序跟随 [direction]，分页时宽高互换。
  final bool verticalWriting;

  /// 接在最后一页正文后面的内容（章末评论区），只占剩下的空白。
  final Widget? tail;

  const ChapterContentHorizontal({
    super.key,
    required this.content,
    required this.padding,
    required this.position,
    required this.direction,
    required this.fontSize,
    this.lineHeight = readerDefaultLineHeight,
    required this.onPositionChange,
    required this.onBoundary,
    this.onPageChanged,
    this.onPageSettled,
    this.canSwitchChapter,
    this.onCenterTap,
    this.onImageLongPress,
    this.pageTurn = ReaderPageTurn.none,
    this.pageTopBar,
    this.pageBottomBarBuilder,
    this.pageSafeInsets = EdgeInsets.zero,
    this.verticalWriting = false,
    this.tail,
    this.openAtEnd = false,
    this.restoreToken = 0,
    this.showOriginalBlank = false,
    this.centerOnPosition = false,
    this.searchHighlights,
    this.searchHighlightColor,
    this.ttsHighlights,
    this.ttsHighlightColor,
    this.onTtsTapPosition,
    this.onUserBrowse,
    this.searchHighlightActive = false,
    this.onSearchHighlightTap,
  });

  @override
  State<ChapterContentHorizontal> createState() =>
      ChapterContentHorizontalState();
}

class ChapterContentHorizontalState extends State<ChapterContentHorizontal>
    with TickerProviderStateMixin {
  PageController? _controller;
  List<ReaderPage> _pages = const [];
  Size? _lastSize;
  double _lastFontSize = 0;
  double _lastLineHeight = 0;
  String? _lastFontFamily;
  EdgeInsets? _lastPadding;
  bool _lastVertical = false;
  double _lastTailReserve = 0;
  int _currentPage = 0;
  bool _switching = false;

  late final ChapterBoundaryPull _pull;
  late final ChapterBoundaryPullPhysics _boundaryPhysics;
  late final ChapterBoundaryPullPhysics _peelPhysics;

  /// 纸张纹理，供仿真翻页在捕获不到旧页时兜底；主题/纯色纸张为空。
  ui.Image? _paperBackTexture;
  String? _paperBackTextureKey;
  int _paperBackTextureSerial = 0;

  /// 仿真翻页每页的捕获边界：把当前页拍成贴图，贴到卷起的纸面上。
  final Map<int, GlobalKey> _pageTurnKeys = {};

  /// 跨页面翻动缓存的正文 widget（不含顶/底栏）；字体、分页或纸张变化时清空。
  final Map<int, Widget> _pageBodyCache = <int, Widget>{};
  List<ReaderPage>? _pageBodyCachePages;
  TextStyle? _pageBodyCacheStyle;
  EdgeInsets? _pageBodyCachePadding;
  double? _pageBodyCacheRuby;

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

  /// 最近一次手指落点，供仿真翻页判断从上方角还是下方角掀起。
  final ValueNotifier<Offset?> _lastPointerDown = ValueNotifier<Offset?>(null);

  /// 当前手指位置，仿真翻页用拖动方向决定折线角度。
  final ValueNotifier<Offset?> _lastPointerPosition =
      ValueNotifier<Offset?>(null);
  DateTime? _lastBoundaryAt;

  /// 音量键/方向键翻页时使用整条侧边卷起，不按手指落点选角。
  final ValueNotifier<bool> _edgePageTurn = ValueNotifier<bool>(false);
  bool _keyTurnInFlight = false;
  int _keyTurnTarget = 0;
  int _keyTurnToken = 0;
  DateTime? _lastKeyTurnAt;

  int get _fontSize => readerFontSizeNotifier.value ?? widget.fontSize;

  bool get _isPeelMode =>
      widget.pageTurn == ReaderPageTurn.peel ||
      readerPageTurnNotifier.value == ReaderPageTurn.peel;

  /// 不做任何翻页动画：滑动也不跟手，直接换页。
  bool get _isInstant =>
      widget.pageTurn == ReaderPageTurn.instant ||
      readerPageTurnNotifier.value == ReaderPageTurn.instant ||
      reduceMotionOf(context);

  double _instantDrag = 0;

  /// 角掀仿真保留可见的翻折过程，但不拖沓；连按时另用更短时长。
  Duration get _turnDuration => _isPeelMode
      ? const Duration(milliseconds: 380)
      : const Duration(milliseconds: 220);

  Curve get _turnCurve =>
      _isPeelMode ? Curves.easeInOutCubic : Curves.easeOut;

  /// 翻到 [target] 页；无动画时直接跳页。
  Future<void> _turnToPage(
    PageController controller,
    int target, {
    required Duration duration,
    required Curve curve,
  }) {
    if (_isInstant) {
      controller.jumpToPage(target);
      return Future<void>.value();
    }
    return controller.animateToPage(target, duration: duration, curve: curve);
  }

  void _onFontFamilyChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onPageTurnChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onPaperChanged() {
    _pageBodyCache.clear();
    _reloadPaperBackTexture();
  }

  /// 仿真翻页时把 PageView 里的旧页整页拍下来；返回的图由叠加层负责释放。
  ui.Image? _capturePageImage(int index) {
    final renderObject =
        _pageTurnKeys[index]?.currentContext?.findRenderObject();
    if (renderObject is! RenderRepaintBoundary) {
      return null;
    }
    try {
      final ratio = (MediaQuery.maybeOf(context)?.devicePixelRatio ?? 2.0)
          .clamp(1.0, 1.25)
          .toDouble();
      return renderObject.toImageSync(pixelRatio: ratio);
    } catch (_) {
      return null;
    }
  }

  void _reloadPaperBackTexture() {
    final paper = ReaderPaper.load();
    final key = '${paper.mode.name}|${paper.builtin}|'
        '${paper.imagePath ?? ''}|${paper.dark}|${paper.grayscale}|'
        '${paper.blurSigma}|${paper.fit.name}';
    if (key == _paperBackTextureKey) {
      return;
    }
    _paperBackTextureKey = key;
    final serial = ++_paperBackTextureSerial;
    paper.loadBackTexture().then((image) {
      if (!mounted || serial != _paperBackTextureSerial) {
        image?.dispose();
        return;
      }
      final old = _paperBackTexture;
      setState(() {
        _paperBackTexture = image;
      });
      if (old != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      }
    });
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
    _pull.reset();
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
    _pull = ChapterBoundaryPull(
      vsync: this,
      onCommitted: (next) {
        if (!_handleBoundary(next)) {
          // 被节流/已在切章中：别让页面一直停在“已让位”状态。
          _pull.reset();
        }
      },
      onInvalid: (next) => _handleBoundary(next),
    );
    _boundaryPhysics = ChapterBoundaryPullPhysics(
      parent: const ClampingScrollPhysics(),
      pull: _pull,
    );
    // 仿真翻页单独用更软的回弹、更高的拖动阈值和更低的甩动速度：
    // 松手后收页更慢，快速轻扫不会一下就翻过去。
    _peelPhysics = ChapterBoundaryPullPhysics(
      parent: const ClampingScrollPhysics(),
      pull: _pull,
      springOverride: const SpringDescription(
        mass: 1,
        stiffness: 60,
        damping: 16,
      ),
      maxFlingVelocityLimit: 2600,
      dragThreshold: 12,
    );
    readerFontSizeNotifier.addListener(_onFontSizeNotifier);
    readerFontFamilyNotifier.addListener(_onFontFamilyChanged);
    readerPageTurnNotifier.addListener(_onPageTurnChanged);
    readerPaperRevision.addListener(_onPaperChanged);
    _reloadPaperBackTexture();
  }

  @override
  void didUpdateWidget(covariant ChapterContentHorizontal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchHighlights != widget.searchHighlights ||
        oldWidget.searchHighlightColor != widget.searchHighlightColor ||
        oldWidget.ttsHighlights != widget.ttsHighlights ||
        oldWidget.ttsHighlightColor != widget.ttsHighlightColor) {
      _pageBodyCache.clear();
    }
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
      _pull.reset(notify: false);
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
    _lastPointerDown.dispose();
    _lastPointerPosition.dispose();
    _edgePageTurn.dispose();
    readerPageTurnNotifier.removeListener(_onPageTurnChanged);
    readerPaperRevision.removeListener(_onPaperChanged);
    _paperBackTextureSerial++;
    _paperBackTexture?.dispose();
    _paperBackTexture = null;
    _pull.dispose();
    super.dispose();
  }

  int get _itemCount => _pages.length;

  /// 拖动进度条时跳到指定页（传入的是内容页下标，从 0 开始）。
  void seekToPage(int index) {
    final controller = _controller;
    if (controller == null || _pages.isEmpty || _switching) {
      return;
    }
    final target = index.clamp(0, _pages.length - 1);
    if ((controller.page ?? 1).round() == target) {
      return;
    }
    _turnToPage(controller, target, duration: _turnDuration, curve: _turnCurve);
  }

  int pageIndexForPosition(ReadPosition position) =>
      _pageForPosition(position);

  /// 当前左右分页边界，按 pageIndex 排序。TTS 用它把跨页句段切开。
  List<TtsPageBoundary> ttsPageBoundaries() {
    final result = <TtsPageBoundary>[];
    for (var i = 0; i < _pages.length; i++) {
      final page = _pages[i];
      if (page.fragments.isEmpty) continue;
      final fragment = page.fragments.first;
      result.add(
        TtsPageBoundary(
          pageIndex: i,
          elementIndex: fragment.elementIndex,
          characterIndex: fragment.isImage ? 0 : fragment.start,
        ),
      );
    }
    return result;
  }

  void revealPage(int pageIndex, {int attempt = 0}) {
    if (!mounted) return;
    final controller = _controller;
    if (_pages.isEmpty ||
        _switching ||
        controller == null ||
        !controller.hasClients) {
      if (attempt < 6) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) revealPage(pageIndex, attempt: attempt + 1);
        });
      }
      return;
    }
    if (pageIndex != _currentPage) {
      getIt<Logger>().i(
        'tts-follow: page=$pageIndex current=$_currentPage attempt=$attempt',
      );
      seekToPage(pageIndex);
    }
  }

  /// TTS 自动跟随当前朗读位置：切到该位置所在页。
  void revealPosition(ReadPosition position, {int attempt = 0}) {
    if (!mounted) return;
    final controller = _controller;
    if (_pages.isEmpty ||
        _switching ||
        controller == null ||
        !controller.hasClients) {
      if (attempt < 6) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) revealPosition(position, attempt: attempt + 1);
        });
      }
      return;
    }
    final target = _pageForPosition(position);
    if (target != _currentPage) {
      getIt<Logger>().i(
        'tts-follow: page=$target current=$_currentPage attempt=$attempt',
      );
      seekToPage(target);
    }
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
        controller.positions.length != 1 ||
        mode == ReaderPageTurn.none ||
        mode == ReaderPageTurn.instant ||
        mode == ReaderPageTurn.peel) {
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
    // 记住进入当前页时用的阅读锚点。旋转时优先用它，而不是用当前页
    // 第一行；否则横屏一页可能从更早的 e6 开始，转回竖屏会被锚到上一页。
    _stableAnchor ??= anchor ?? widget.position;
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
    if (index != previousPage && !_suppressStableAnchor) {
      widget.onPageSettled?.call(index, _pages.length);
    }
  }

  bool _canSwitch(bool next) => widget.canSwitchChapter?.call(next) ?? true;

  bool _handleBoundary(bool next) {
    if (_switching) {
      return false;
    }
    final now = DateTime.now();
    if (_lastBoundaryAt != null &&
        now.difference(_lastBoundaryAt!).inMilliseconds < 800) {
      return false;
    }
    _lastBoundaryAt = now;
    _switching = true;
    if (!widget.onBoundary(next)) {
      // 没有真的切章就不能锁住翻页，否则在最后一章末尾再翻会卡死在这一页。
      _switching = false;
      return false;
    }
    // 一旦开始切章就锁住所有翻页/触摸；等新章节内容回来后 didUpdateWidget
    // 会解除。执行前可以打断，进入执行后不能翻当前章其它页。
    if (mounted) {
      setState(() {});
    }
    return true;
  }

  /// 音量键/方向键/快速点按翻页。上一段动画还没播完时，直接把上一段
  /// 跳到目标页（跳过剩余帧），再从目标页开始下一页的短动画；不挡触摸，
  /// 快速点击也能继续翻页，同时不会在动画中途被截断乱飞。
  void turnPage(bool next, {bool edge = false}) {
    final controller = _controller;
    if (controller == null || _pages.isEmpty || _switching) {
      return;
    }
    _edgePageTurn.value = edge;
    final now = DateTime.now();
    final rapid = _keyTurnInFlight ||
        (_lastKeyTurnAt != null &&
            now.difference(_lastKeyTurnAt!).inMilliseconds < 450);
    if (_keyTurnInFlight) {
      _finishKeyTurnNow();
    } else {
      _settlePageNow();
    }
    _startKeyTurn(next, edge, rapid: rapid);
  }

  void _settlePageNow() {
    final controller = _controller;
    if (controller == null || !controller.hasClients) {
      return;
    }
    final page = controller.page ?? 0;
    final atRest = (page - page.roundToDouble()).abs() < 0.001;
    if (atRest && !controller.position.isScrollingNotifier.value) {
      return;
    }
    controller.jumpToPage(page.round());
  }

  void _finishKeyTurnNow() {
    final controller = _controller;
    _keyTurnToken++;
    _keyTurnInFlight = false;
    if (controller != null && controller.hasClients) {
      controller.jumpToPage(_keyTurnTarget);
    }
  }

  void _startKeyTurn(bool next, bool edge, {required bool rapid}) {
    final controller = _controller;
    if (controller == null || _pages.isEmpty) {
      _keyTurnInFlight = false;
      return;
    }
    _edgePageTurn.value = edge;
    final base = (controller.page ?? 0).round();
    final target = base + (next ? 1 : -1);
    if (target < 0 || target >= _pages.length) {
      _keyTurnInFlight = false;
      _keyTurnToken++;
      _pull.startTap(
        next,
        canSwitch: _canSwitch(next),
        animate: !_isInstant,
      );
      return;
    }
    _lastKeyTurnAt = DateTime.now();
    _keyTurnTarget = target;
    _keyTurnInFlight = true;
    final token = ++_keyTurnToken;
    unawaited(
      _turnToPage(
            controller,
            target,
            duration: rapid
                ? const Duration(milliseconds: 160)
                : _turnDuration,
            curve: rapid ? Curves.easeOutCubic : _turnCurve,
          )
          .whenComplete(() {
        if (!mounted || token != _keyTurnToken) {
          return;
        }
        _keyTurnInFlight = false;
      }),
    );
  }

  /// 点在左右翻页区时是否翻到下一页；中间区域返回 null。
  ///
  /// 从右往左读时下一页在左边，与滑动、方向键一致。
  bool? _tapTurnsNext(double dx, double width) {
    final ratio = dx / width;
    if (ratio >= 0.3 && ratio <= 0.7) {
      return null;
    }
    return (ratio > 0.7) != widget.direction.isRightToLeft;
  }

  void _handleTap(Offset localPosition, double width) {
    _suppressStableAnchor = false;
    if (_switching) {
      return;
    }
    final hasSearchHighlight = widget.searchHighlightActive;
    if (hasSearchHighlight) {
      // 搜索高亮：点击正文先清高亮。左右翻页区继续翻页；中间/非翻页区
      // 只清除，不呼出 HUD。拖拽翻页不经过这里，不当作点击。
      widget.onSearchHighlightTap?.call();
    }
    final controller = _controller;
    if (controller == null) {
      return;
    }
    final next = _tapTurnsNext(localPosition.dx, width);
    if (next != null) {
      widget.onUserBrowse?.call();
      turnPage(next, edge: true);
      return;
    }
    if (!hasSearchHighlight) {
      widget.onCenterTap?.call();
    }
  }

  /// 点击取消当前文字选区后，如果落点在左右翻页区则继续翻页。
  void tapAfterDismiss(Offset localPosition) {
    _suppressStableAnchor = false;
    if (_switching || _lastWidth <= 0) {
      return;
    }
    final next = _tapTurnsNext(localPosition.dx, _lastWidth);
    if (next != null) {
      turnPage(next, edge: true);
    }
  }

  ReaderPageTurn? _loggedPageTurn;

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
        final style = readerTextStyle(
          context,
          fontSize: _fontSize,
          lineHeight: widget.lineHeight,
        );
        final effectiveFontSize = style.fontSize!;
        // 列宽取整：可用宽度裁到整数个汉字，零头左右平分 → 满行左右边界对齐。
        final vertical = widget.verticalWriting;
        // 直排的列会顶到页面自带的顶栏/底栏，上下各让出一条。
        final barTop =
            vertical && widget.pageTopBar != null ? _verticalBarInset : 0.0;
        final barBottom = vertical && widget.pageBottomBarBuilder != null
            ? _verticalBarInset
            : 0.0;
        final column = cjkColumn(
          style,
          vertical
              ? size.height - padding.vertical - barTop - barBottom
              : size.width - padding.horizontal,
        );
        final paperPadding = EdgeInsets.only(
          left: padding.left + (vertical ? 0 : column.inset),
          right: padding.right + (vertical ? 0 : column.inset),
          top: padding.top + barTop + (vertical ? column.inset : 0),
          bottom: padding.bottom + barBottom + (vertical ? column.inset : 0),
        );
        // 用实际渲染的宽度分页，不用取整得到的宽度，避免浮点误差。
        // 直排时一「行」就是一列，长度是页面高度。
        final contentWidth = vertical
            ? size.height - paperPadding.vertical
            : size.width - paperPadding.horizontal;
        // 首行上方的注音要画在文字上方：留一条等高的空隙（分页高度同步扣掉），
        // 否则第一行的注音会被 ClipRect 裁掉。
        final rubyInset = style.fontSize! * 0.7;
        final contentHeight = vertical
            ? size.width - padding.horizontal - rubyInset
            : size.height - padding.vertical - rubyInset - 28;

        // 直排时评论区在正文旁边，需要的是宽度；窄屏上也给正文留几列。
        final tailReserve = widget.tail == null
            ? 0.0
            : vertical
                ? math.min(280.0, contentHeight * 0.75)
                : math.min(200.0, contentHeight * 0.5);
        if (_pages.isEmpty ||
            _lastTailReserve != tailReserve ||
            _lastSize != size ||
            _lastFontSize != effectiveFontSize ||
            _lastLineHeight != widget.lineHeight ||
            _lastFontFamily != activeReaderFontFamily ||
            _lastShowBlank != widget.showOriginalBlank ||
            _lastVertical != vertical ||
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
          _lastFontSize = effectiveFontSize;
          _lastLineHeight = widget.lineHeight;
          _lastFontFamily = activeReaderFontFamily;
          _lastPadding = padding;
          _lastVertical = vertical;
          _lastTailReserve = tailReserve;
          _pages = paginateChapter(
            elements: widget.content.elements,
            style: style,
            width: contentWidth,
            locale: Localizations.maybeLocaleOf(context),
            height: contentHeight,
            includeBlankText: widget.showOriginalBlank,
            alignToStart: false,
            centerOn: null,
            tailReserve: tailReserve,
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

        final rtl = widget.direction.isRightToLeft;
        final instant = _isInstant;
        _pull.instant = instant;
        final pageView = PageView.builder(
          clipBehavior: Clip.none,
          controller: controller,
          reverse: rtl,
          // 前后各多放一页，由 _PreparedPage 趁停下时排好；仿真翻页要截取
          // 整页画面，不预先准备。
          allowImplicitScrolling: !_isPeelMode,
          physics: _switching || instant
              ? const NeverScrollableScrollPhysics()
              : (_isPeelMode ? _peelPhysics : _boundaryPhysics),
          itemCount: _itemCount,
          onPageChanged: _onPageChanged,
          itemBuilder: (context, index) {
            // 顶/底栏属于页面本身：所有动画都随页面移动
            final isPeel = _isPeelMode;
            final Widget content = isPeel
                ? RepaintBoundary(
                    key: _pageTurnKeys.putIfAbsent(index, GlobalKey.new),
                    child: _buildOpaquePage(
                      index,
                      style,
                      paperPadding,
                      rubyInset,
                      safe,
                    ),
                  )
                : _buildPageContent(
                    index,
                    style,
                    paperPadding,
                    rubyInset,
                    safe,
                  );
            return _TurnAnimatedPage(
              controller: controller,
              index: index,
              width: size.width,
              rtl: rtl,
              pageTurn: widget.pageTurn,
              safeInsets: safe,
              child: isPeel
                  ? content
                  : _PreparedPage(
                      controller: controller,
                      index: index,
                      child: content,
                    ),
            );
          },
        );
        final gesturePageView = Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (event) {
            if (_keyTurnInFlight) {
              _finishKeyTurnNow();
            } else {
              _settlePageNow();
            }
            _edgePageTurn.value = false;
            _lastPointerDown.value = event.localPosition;
            _lastPointerPosition.value = event.localPosition;
          },
          onPointerMove: (event) {
            _lastPointerPosition.value = event.localPosition;
          },
          onPointerUp: (_) {
            _lastPointerPosition.value = null;
          },
          onPointerCancel: (_) {
            _lastPointerPosition.value = null;
          },
          // 始终保留同一个 GestureDetector 外壳。无动画开关切回/切出时
          // 如果改变 PageView 的父节点类型，旧、新 PageView 会短暂共用
          // 同一个 PageController，controller.page 会抛 Bad state: Too many
          // elements，页面会灰掉到下一次重建才恢复。
          child: GestureDetector(
            supportedDevices: stepDragDevices,
            onHorizontalDragStart: instant ? (_) => _instantDrag = 0 : null,
            onHorizontalDragUpdate: instant
                ? (details) => _instantDrag += details.delta.dx
                : null,
            onHorizontalDragEnd: instant
                ? (_) {
                    if (_instantDrag.abs() < stepDragThreshold) {
                      return;
                    }
                    _suppressStableAnchor = false;
                    widget.onUserBrowse?.call();
                    turnPage((_instantDrag < 0) != rtl);
                  }
                : null,
            child: pageView,
          ),
        );

        return NotificationListener<ScrollNotification>(
          // 用户真实拖动时解除锚点抑制；拉到首/末页继续拉 → 让位提示/切章
          onNotification: (notification) {
            if (notification is ScrollStartNotification &&
                notification.dragDetails != null) {
              _suppressStableAnchor = false;
              widget.onUserBrowse?.call();
              if (showDebugTools) {
                getIt<Logger>().i(
                  'reader-gesture: horizontal drag start '
                  'page=$_currentPage/${_pages.length}',
                );
              }
            }
            if (notification is ScrollEndNotification) {
              _pull.endDrag(canSwitch: _canSwitch(_pull.next));
            }
            return false;
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) => _handleTap(details.localPosition, size.width),
            child: AnimatedBuilder(
              animation: _pull,
              child: gesturePageView,
              builder: (context, child) {
                final travel = _pull.travel;
                final gapLeft = rtl ? _pull.next : !_pull.next;
                final translateX = _pull.next == rtl ? travel : -travel;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Transform.translate(
                      offset: Offset(translateX, 0),
                      child: child,
                    ),
                    ValueListenableBuilder<ReaderPageTurn>(
                      valueListenable: readerPageTurnNotifier,
                      builder: (context, mode, _) {
                        if (mode != ReaderPageTurn.peel) {
                          return const SizedBox.shrink();
                        }
                        return CornerPeelOverlay(
                          controller: controller,
                          pageCount: _pages.length,
                          rtl: rtl,
                          size: size,
                          paperColor: ReaderPaper.load().surfaceColor(context),
                          paperTexture: _paperBackTexture,
                          capturePage: _capturePageImage,
                          pointerDown: _lastPointerDown,
                          pointerPosition: _lastPointerPosition,
                          edgeTurn: _edgePageTurn,
                          pageBuilder: (index) => _buildOpaquePage(
                            index,
                            style,
                            paperPadding,
                            rubyInset,
                            safe,
                          ),
                        );
                      },
                    ),
                    if (_pull.visible && travel > 0.5)
                      _pullEdgeShadow(size.width, travel, gapLeft),
                    if (_pull.visible && travel > 0.5)
                      Positioned(
                        top: 0,
                        bottom: 0,
                        left: gapLeft ? 0 : null,
                        right: gapLeft ? null : 0,
                        width: travel,
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: ChapterBoundaryHint(
                              horizontal: true,
                              next: _pull.next,
                              rtl: rtl,
                              phase: _pull.phase,
                              ready: _pull.ready,
                              canSwitch: _canSwitch(_pull.next),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  /// 拉动让位时贴在页面边缘的阴影（和翻页阴影同款：22px、越靠页边越深），
  /// 画在提示词下面，不会盖住提示文字。
  Widget _pullEdgeShadow(double width, double travel, bool gapLeft) {
    final shadowWidth = travel.clamp(0.0, 22.0).toDouble();
    final alpha = (travel / _pull.readyTravel).clamp(0.0, 1.0).toDouble();
    final dark = Colors.black.withValues(alpha: 0.62 * alpha);
    final clear = Colors.black.withValues(alpha: 0);
    final left = gapLeft ? travel - shadowWidth : width - travel;
    return Positioned(
      top: 0,
      bottom: 0,
      left: left,
      width: shadowWidth,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: gapLeft ? [clear, dark] : [dark, clear],
            ),
          ),
        ),
      ),
    );
  }

  /// 正文 widget 只在分页/字体/留白变化时重建，翻页与快速连翻复用；
  /// 顶栏/底栏仍每次按当前状态构建。
  Widget _cachedPageBody(
    int index,
    TextStyle style,
    EdgeInsets paperPadding,
    double rubyInset,
  ) {
    if (!identical(_pageBodyCachePages, _pages) ||
        _pageBodyCacheStyle != style ||
        _pageBodyCachePadding != paperPadding ||
        _pageBodyCacheRuby != rubyInset) {
      _pageBodyCache.clear();
      _pageBodyCachePages = _pages;
      _pageBodyCacheStyle = style;
      _pageBodyCachePadding = paperPadding;
      _pageBodyCacheRuby = rubyInset;
    }
    final cached = _pageBodyCache.remove(index);
    if (cached != null) {
      _pageBodyCache[index] = cached;
      return cached;
    }
    final body = Padding(
      padding: paperPadding,
      // 系统字体缩放已经算进 style。
      child: MediaQuery.withNoTextScaling(
        child: _buildPage(_pages[index], style, rubyInset),
      ),
    );
    if (_pageBodyCache.length >= 8) {
      _pageBodyCache.remove(_pageBodyCache.keys.first);
    }
    _pageBodyCache[index] = body;
    return body;
  }

  /// 把章末评论区放进最后一页正文剩下的空白里。
  Widget _withTail(
    Widget body,
    Widget tail,
    ReaderPage page,
    EdgeInsets padding,
    double rubyInset,
  ) {
    const gap = 12.0;
    if (page.fragments.last.isImage) {
      // 图片独占整页：缩小图片，评论区放在下面。
      return LayoutBuilder(
        builder: (context, constraints) {
          final height = math.min(
            240.0,
            (constraints.maxHeight - padding.vertical) / 2,
          );
          return Stack(
            fit: StackFit.expand,
            children: [
              Padding(
                padding: EdgeInsets.only(bottom: height + gap),
                child: body,
              ),
              Positioned(
                left: padding.left,
                right: padding.right,
                bottom: padding.bottom,
                height: height,
                child: tail,
              ),
            ],
          );
        },
      );
    }
    final start = page.used + rubyInset + gap;
    if (!widget.verticalWriting) {
      return Stack(
        fit: StackFit.expand,
        children: [
          body,
          Positioned(
            left: padding.left,
            right: padding.right,
            top: padding.top + start,
            bottom: padding.bottom,
            child: tail,
          ),
        ],
      );
    }
    // 直排：接在最后一列旁边，宽屏上不拉得太宽。
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(
          480.0,
          math.max(0.0, constraints.maxWidth - padding.horizontal - start),
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            body,
            Positioned(
              left: _mirroredColumns ? padding.left + start : null,
              right: _mirroredColumns ? null : padding.right + start,
              top: padding.top,
              bottom: padding.bottom,
              width: width,
              child: tail,
            ),
          ],
        );
      },
    );
  }

  /// 构建一页正文 + 顶/底栏（不含纸张背景）。
  Widget _buildPageContent(
    int index,
    TextStyle style,
    EdgeInsets paperPadding,
    double rubyInset,
    EdgeInsets safe, {
    bool includeFooter = true,
  }) {
    var body = _cachedPageBody(index, style, paperPadding, rubyInset);
    if (widget.tail case final tail? when index == _pages.length - 1) {
      body = _withTail(body, tail, _pages[index], paperPadding, rubyInset);
    }
    final showFooter = includeFooter && widget.pageBottomBarBuilder != null;
    return widget.pageTopBar == null && !showFooter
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
              if (showFooter)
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
  }

  /// 构建供仿真翻页使用的整页：纸张背景 + 页面内容。
  Widget _buildOpaquePage(
    int index,
    TextStyle style,
    EdgeInsets paperPadding,
    double rubyInset,
    EdgeInsets safe, {
    bool includeFooter = true,
  }) {
    final paper = ReaderPaper.load();
    return Stack(
      fit: StackFit.expand,
      children: [
        // 纸张是 theme 模式时 ReaderBackground 是空的，必须再垫一层不透明
        // 底色，否则翻页叠加层会透出下面正在滑动的 PageView。
        ColoredBox(color: paper.surfaceColor(context)),
        ReaderBackground(paper: paper, fill: false),
        _buildPageContent(
          index,
          style,
          paperPadding,
          rubyInset,
          safe,
          includeFooter: includeFooter,
        ),
      ],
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
            // 与上下模式一致：长按图片进全屏查看器，单击交给外层
            // _handleTap 切换 HUD/翻页。手势只包住实际绘制出来的图片。FittedBox 负责缩放，
            // 里层 GestureDetector 的命中区域就跟着图片大小走。
            final src = element.src;
            if (src.startsWith('http://') || src.startsWith('https://')) {
              return _ReaderImagePage(
                src: src,
                onOpen: widget.onImageLongPress,
              );
            }
            return SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.contain,
                child: ReaderImageGesture(
                  onOpen: widget.onImageLongPress == null
                      ? null
                      : () => widget.onImageLongPress!(element.src),
                  child: CachedImage(
                    url: element.src,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            );
          }
        }
        final mirrored = _mirroredColumns;
        final first = widget.content.elements[page.anchor.elementIndex];
        final titlePage = first is HeadingContent && first.ownPage;
        final text = Padding(
          // 镜像后注音画在行的另一侧，空隙也留到末尾。
          padding: mirrored
              ? EdgeInsets.only(bottom: topInset)
              : EdgeInsets.only(top: topInset),
          child: Column(
            // 卷名页居中。
            mainAxisAlignment: titlePage
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            crossAxisAlignment: titlePage
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              if (titlePage) const SizedBox(width: double.infinity),
              for (final fragment in page.fragments)
                _buildText(
                  fragment,
                  style,
                  isLast: identical(fragment, page.fragments.last),
                ),
            ],
          ),
        );
        return ClipRect(
          child: widget.verticalWriting
              // 整页顺时针转 90°：行变成从右往左的列，汉字再由 VerticalText 转正。
              // 单独成层：翻页动画的每一帧只移动图层，不重画几百个字。
              ? RepaintBoundary(
                  // 从左往右读时再左右镜像一次，列就从左往右排。
                  child: Transform.flip(
                    flipX: mirrored,
                    child: RotatedBox(quarterTurns: 1, child: text),
                  ),
                )
              : text,
        );
      },
    );
  }

  /// 直排且从左往右读：列从左往右排。
  bool get _mirroredColumns =>
      widget.verticalWriting && !widget.direction.isRightToLeft;

  Widget _buildText(
    PageFragment fragment,
    TextStyle style, {
    required bool isLast,
  }) {
    final element = widget.content.elements[fragment.elementIndex];
    // 标题块整段渲染（字号层级由 chapterHeadingStyle 决定）。
    if (element is HeadingContent) {
      final ttsRanges = widget.ttsHighlights?[fragment.elementIndex];
      final headingStyle = chapterHeadingStyle(style, element.level);
      final span = TextSpan(
        // 与分页量高一致，也做简繁转换。
        text: ZhConversion.convert(element.text),
        style: ttsRanges != null && ttsRanges.isNotEmpty
            ? headingStyle.copyWith(
                backgroundColor: widget.ttsHighlightColor,
              )
            : headingStyle,
      );
      final heading = widget.verticalWriting
          ? VerticalText(span: span, mirrored: _mirroredColumns)
          : Text.rich(span);
      return Padding(
        padding: EdgeInsets.only(
          // 标题落在页尾时，间距留给下一页，不撑出本页。
          bottom: isLast ? 0 : chapterHeadingGap(headingStyle),
        ),
        child: widget.onTtsTapPosition == null
            ? heading
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onTtsTapPosition!(
                  fragment.elementIndex,
                  0,
                ),
                child: heading,
              ),
      );
    }
    if (element is! TextContent) {
      return const SizedBox.shrink();
    }
    return LinkedRubyText(
      element: element,
      elementIndex: fragment.elementIndex,
      style: style,
      start: fragment.start,
      end: fragment.end,
      searchRanges: widget.searchHighlights?[fragment.elementIndex],
      searchHighlightColor: widget.searchHighlightColor,
      ttsRanges: widget.ttsHighlights?[fragment.elementIndex],
      ttsHighlightColor: widget.ttsHighlightColor,
      onTtsTapPosition: widget.onTtsTapPosition,
      vertical: widget.verticalWriting,
      mirrored: _mirroredColumns,
    );
  }
}

/// 前后页趁停下时先排好。
///
/// 排一页直排文字要几十毫秒，留到翻页动画的第一帧才做就会顿一下。
/// 看不见时先占位，停下来以后再逐页放入；已经看得见就立刻放入。
class _PreparedPage extends StatefulWidget {
  final PageController controller;
  final int index;
  final Widget child;

  const _PreparedPage({
    required this.controller,
    required this.index,
    required this.child,
  });

  @override
  State<_PreparedPage> createState() => _PreparedPageState();
}

class _PreparedPageState extends State<_PreparedPage> {
  static const _idle = Duration(milliseconds: 120);

  final _registrar = _PageSelectionRegistrar();
  Widget? _shown;
  Timer? _timer;

  double get _distance {
    final controller = widget.controller;
    // 首次布局途中还没有滚动范围，此时只会用到初始页。
    if (controller.positions.length != 1 ||
        !controller.position.hasContentDimensions) {
      return (controller.initialPage - widget.index).toDouble();
    }
    return (controller.page ?? controller.initialPage.toDouble()) -
        widget.index;
  }

  bool get _visible => _distance.abs() < 0.999;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onScroll);
    _refresh();
  }

  @override
  void didUpdateWidget(_PreparedPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onScroll);
      widget.controller.addListener(_onScroll);
    }
    _refresh();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _registrar.parent = SelectionContainer.maybeOf(context);
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.controller.removeListener(_onScroll);
    super.dispose();
  }

  void _refresh() {
    if (_visible) {
      _shown = widget.child;
      _registrar.active = true;
    }
    _schedule();
  }

  void _onScroll() {
    if (_visible && !identical(_shown, widget.child)) {
      setState(() => _shown = widget.child);
    }
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    if (_visible && _registrar.active) {
      return;
    }
    // 先准备下一页，再准备上一页，不挤在同一帧。
    _timer = Timer(_distance > 0 ? _idle * 2 : _idle, () {
      _registrar.active = _visible;
      if (!identical(_shown, widget.child)) {
        setState(() => _shown = widget.child);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return SelectionRegistrarScope(
      registrar: _registrar,
      child: _shown ?? const SizedBox.expand(),
    );
  }
}

/// 只把看得见的页交给外层的选区，否则「全选」会选到前后页的文字。
class _PageSelectionRegistrar implements SelectionRegistrar {
  final _selectables = <Selectable>{};
  SelectionRegistrar? _parent;
  var _active = false;

  set parent(SelectionRegistrar? value) {
    if (identical(value, _parent)) {
      return;
    }
    _detach();
    _parent = value;
    _attach();
  }

  bool get active => _active;
  set active(bool value) {
    if (value == _active) {
      return;
    }
    _detach();
    _active = value;
    _attach();
  }

  void _attach() {
    if (_active) {
      for (final selectable in _selectables) {
        _parent?.add(selectable);
      }
    }
  }

  void _detach() {
    if (_active) {
      for (final selectable in _selectables) {
        _parent?.remove(selectable);
      }
    }
  }

  @override
  void add(Selectable selectable) {
    _selectables.add(selectable);
    if (_active) {
      _parent?.add(selectable);
    }
  }

  @override
  void remove(Selectable selectable) {
    if (_selectables.remove(selectable) && _active) {
      _parent?.remove(selectable);
    }
  }
}

/// 诊断用：上一次记录过的 delta，避免每帧刷日志。
double _lastTurnDelta = -9;

/// 左右翻页动画：只改变「页」的视觉，不改分页结果。
///
/// 注意：页面本身是透明的（背景由 ReaderBackground 统一绘制），
/// 所以动画过程中两页会重叠成「字叠字」。因此翻页时给每页铺一层纸张色，
/// 动画结束再恢复透明；不能用 BoxShadow，否则会在透明页上留下黑色阴影。
class _TurnAnimatedPage extends StatefulWidget {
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
  State<_TurnAnimatedPage> createState() => _TurnAnimatedPageState();
}

class _TurnAnimatedPageState extends State<_TurnAnimatedPage> {
  /// 翻页一开始外层结构就会变（加上位移、淡出等）。用固定的 key 让正文
  /// 整块搬过去，否则旧页会被拆掉重排一次，和新页挤在同一帧里。
  final _contentKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ReaderPageTurn>(
      valueListenable: readerPageTurnNotifier,
      builder: (context, mode, _) => _buildWithMode(context, mode),
    );
  }

  Widget _buildWithMode(BuildContext context, ReaderPageTurn mode) {
    final _TurnAnimatedPage(:controller, :index, :width, :rtl, :safeInsets) =
        widget;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        // 重建瞬间旧、新 PageView 可能短暂同时 attach 同一个 controller；
        // 此时 controller.page 会抛 Bad state: Too many elements。没有唯一
        // position 时按本页静止处理，避免整帧异常导致灰屏。
        final canReadPage =
            controller.hasClients && controller.positions.length == 1;
        final page = canReadPage ? (controller.page ?? 0) : index.toDouble();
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
        // 纸张设置开关：开启（或纸张本身没有图案）时抵消 PageView 位移，
        // 让整屏图案固定；关闭时背景跟随页面移动，形成新页图案覆盖旧页。
        final paper = ReaderPaper.load();
        final fixedBackground = paper.fixedTurnBackground ||
            (paper.mode != ReaderPaperMode.builtin &&
                paper.mode != ReaderPaperMode.image);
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
                left: fixedBackground ? -pageLeft : 0,
                top: 0,
                width: mq.size.width,
                height: mq.size.height,
                child: ReaderBackground(paper: paper, fill: false),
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
          case ReaderPageTurn.peel:
            // 角掀仿真由 ChapterContentHorizontal 上的叠加层负责；
            // 这里保留普通页面，让叠加层能在上面接管整页绘制。
            return content;
          case ReaderPageTurn.translate:
            if (delta > 0) {
              final fade = (1 - (delta - 0.15) / 0.7).clamp(0.0, 1.0);
              return Opacity(opacity: fade, child: opaque);
            }
            return opaque;
          case ReaderPageTurn.none:
          case ReaderPageTurn.instant:
            return content;
        }
      },
      child: KeyedSubtree(key: _contentKey, child: widget.child),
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


/// 横向分页里的单图页。图片本身仍用 FittedBox 只让手势覆盖实际图片，
/// 但加载圈放在 FittedBox 外面，避免 36px 的进度圈被放大成整页。
class _ReaderImagePage extends StatefulWidget {
  final String src;
  final ValueChanged<String>? onOpen;

  const _ReaderImagePage({
    required this.src,
    this.onOpen,
  });

  @override
  State<_ReaderImagePage> createState() => _ReaderImagePageState();
}

class _ReaderImagePageState extends State<_ReaderImagePage> {
  bool _finished = false;
  bool _failed = false;

  @override
  void didUpdateWidget(covariant _ReaderImagePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.src != widget.src) {
      _finished = false;
      _failed = false;
    }
  }

  void _onLoaded() {
    if (!mounted || _finished) {
      return;
    }
    setState(() => _finished = true);
  }

  void _onError() {
    if (!mounted || _finished) {
      return;
    }
    setState(() {
      _finished = true;
      _failed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        FittedBox(
          fit: BoxFit.contain,
          child: ReaderImageGesture(
            onOpen: widget.onOpen == null
                ? null
                : () => widget.onOpen!(widget.src),
            child: CachedImage(
              url: widget.src,
              fit: BoxFit.contain,
              showProgressIndicator: false,
              showErrorPlaceholder: false,
              onLoaded: _onLoaded,
              onError: _onError,
            ),
          ),
        ),
        if (!_finished)
          const Center(
            child: SizedBox(
              width: 36,
              height: 36,
              child: AppLoadingIndicator(strokeWidth: 2.5),
            ),
          ),
        if (_failed)
          const Center(
            child: Icon(Icons.broken_image_outlined, size: 48),
          ),
      ],
    );
  }
}

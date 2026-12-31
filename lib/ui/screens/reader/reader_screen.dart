import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/global/app_theme_cubit.dart';
import 'package:masiro/bloc/screen/comments/comments_screen_bloc.dart';
import 'package:masiro/bloc/screen/reader/reader_screen_bloc.dart';
import 'package:masiro/bloc/screen/reader/reader_screen_event.dart';
import 'package:masiro/bloc/screen/reader/reader_screen_state.dart';
import 'package:masiro/data/repository/history_repository.dart';
import 'package:masiro/data/repository/home_widget_service.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/chapter.dart';
import 'package:masiro/misc/chapter_search.dart';
import 'package:masiro/misc/color_compat.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/debug_tools.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/eink_page_flash.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/reader_font.dart';
import 'package:masiro/misc/reader_paper.dart';
import 'package:masiro/misc/render.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/share.dart';
import 'package:masiro/misc/system_library.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/volume_keys.dart';
import 'package:masiro/tts/reader_tts_service.dart';
import 'package:masiro/tts/tts_content.dart';
import 'package:masiro/tts/tts_log.dart';
import 'package:masiro/tts/tts_settings_store.dart';
import 'package:masiro/tts/ui/tts_floating_control.dart';
import 'package:masiro/tts/ui/tts_overlay_controller.dart';
import 'package:masiro/ui/screens/reader/bottom_bar.dart';
import 'package:masiro/ui/screens/reader/boundary_pull.dart';
import 'package:masiro/ui/screens/reader/chapter_actions_button.dart';
import 'package:masiro/ui/screens/reader/chapter_content_horizontal.dart';
import 'package:masiro/ui/screens/reader/chapter_content_scroll.dart';
import 'package:masiro/ui/screens/reader/chapter_end_comments.dart';
import 'package:masiro/ui/screens/reader/chapter_list_sheet.dart';
import 'package:masiro/ui/screens/reader/chapter_paywall_view.dart';
import 'package:masiro/ui/screens/reader/page_edge_shadow.dart';
import 'package:masiro/ui/screens/reader/payment_detail.dart';
import 'package:masiro/ui/screens/reader/reader_progress.dart';
import 'package:masiro/ui/screens/reader/reward_dialog.dart';
import 'package:masiro/ui/screens/reader/ruby_text.dart';
import 'package:masiro/ui/screens/reader/settings_sheet.dart';
import 'package:masiro/ui/screens/reader/top_bar.dart';
import 'package:masiro/ui/screens/reader/vertical_selection_delegate.dart';
import 'package:masiro/ui/widgets/keyboard_control.dart';
import 'package:masiro/ui/widgets/keyboard_navigation.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
import 'package:masiro/ui/widgets/system_library_dialog.dart';
import 'package:url_launcher/url_launcher.dart';

const _filesChannel = MethodChannel('com.qingnovel.masiro/files');

/// 阅读页构建标识：日志里用来确认装的是哪一版修复包。
const _readerBuildTag = '2026-12-16-fix4';

enum _ReaderShell { loading, paywall, reader }

_ReaderShell _readerShell(ReaderScreenState state) {
  if (state is ReaderScreenInitialState) {
    return _ReaderShell.loading;
  }
  if (state is ReaderScreenLoadedState &&
      !state.chapterDetail.levelLimited &&
      state.chapterDetail.paymentInfo != null) {
    return _ReaderShell.paywall;
  }
  return _ReaderShell.reader;
}

class _ReaderLoadingPage extends StatelessWidget {
  const _ReaderLoadingPage();

  @override
  Widget build(BuildContext context) {
    // 桌面端没有系统返回键，加载慢时也要能退出。
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(backgroundColor: Colors.transparent),
      body: const Center(child: AppLoadingIndicator()),
    );
  }
}

class _ChapterSearchSheetResult {
  const _ChapterSearchSheetResult({
    required this.keyword,
    required this.hit,
  });

  final String keyword;
  final ChapterSearchHit hit;
}

class _ChapterSearchHighlight {
  const _ChapterSearchHighlight({
    required this.chapterId,
    required this.firstLineIndent,
    required this.ranges,
  });

  final int chapterId;
  final bool firstLineIndent;

  /// elementIndex -> 该元素内的绝对命中区间。
  final Map<int, List<TextSearchRange>> ranges;
}

/// 方向键翻到下一页（true）还是上一页（false）；不是方向键时返回 null。
///
/// 从右往左翻页时下一页在左边，左右键随之互换；上下键不变。
@visibleForTesting
bool? arrowKeyTurnsNext(LogicalKeyboardKey key, {required bool rightToLeft}) {
  return switch (key) {
    LogicalKeyboardKey.arrowUp => false,
    LogicalKeyboardKey.arrowDown => true,
    LogicalKeyboardKey.arrowLeft => rightToLeft,
    LogicalKeyboardKey.arrowRight => !rightToLeft,
    _ => null,
  };
}

/// 阅读状态里会影响正文排版的部分：任何一项变化都要重建缓存的正文。
///
/// 漏掉某一项时，上下滚动模式会一直显示旧正文（字号曾因此无法调整）。
@visibleForTesting
int readerBodyStateKey(ReaderScreenLoadedState state) {
  final settings = state.readerSettings;
  return Object.hash(
    state.chapterDetail.chapterId,
    state.chapterDetail.content,
    state.fontSize,
    settings.direction,
    settings.verticalWriting,
    settings.allowTextSelection,
    settings.lineHeight,
    settings.horizontalMargin,
    settings.verticalMargin,
    settings.firstLineIndent,
    settings.showOriginalBlank,
    settings.showEndComments,
  );
}

class ReaderScreen extends StatefulWidget {
  final int novelId;
  final int chapterId;
  final String? novelTitle;
  final String? coverUrl;
  final int? initialTtsPageIndex;
  final ReadPosition? initialTtsPosition;
  final bool resumeTts;

  /// 从小说详情页打开：下面一层就是详情页。
  final bool openedFromNovel;

  const ReaderScreen({
    super.key,
    required this.novelId,
    required this.chapterId,
    this.novelTitle,
    this.coverUrl,
    this.initialTtsPageIndex,
    this.initialTtsPosition,
    this.resumeTts = false,
    this.openedFromNovel = false,
  });

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin, RouteAware {
  int? _lastReadChapterIdForPopResult;
  ModalRoute<void>? _ttsRoute;

  /// 旋转过程中的纸张遮罩：系统旋转动画期间会短暂露出窗口底色，
  /// 用纸张色盖一层，动画结束再淡出。
  bool _rotating = false;
  final EinkPageFlashController _einkFlash = EinkPageFlashController();
  int? _einkLastChapterId;

  Timer? _rotateTimer;
  Timer? _ttsPageTimer;
  final Set<String> _ttsFiredPages = <String>{};
  String? _ttsFollowedSegment;
  int? _lastTtsChapterSeen;
  int? _pendingTtsChapter;
  bool _ttsFollowPaused = false;
  bool _ttsWasActive = false;
  DateTime? _lastTtsTextTapAt;
  int? _pendingInitialTtsPage;
  bool _resumeTtsAttempted = false;
  bool _ttsExitHandled = false;

  Size? _lastMetricsSize;

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    if (!mounted) {
      return;
    }
    // 安全区诊断：每次 metrics 变化都按数值打一条（Size/EdgeInsets 直接插值
    // 会被打成 Instance of ...，所以这里逐项取数值）。
    if (showDebugTools) {
      final mq = MediaQuery.maybeOf(context);
      if (mq != null) {
        getIt<Logger>().i(
          'reader-metrics: w=${mq.size.width.toStringAsFixed(0)} '
          'h=${mq.size.height.toStringAsFixed(0)} '
          'land=${mq.orientation == Orientation.landscape} '
          'padT=${mq.padding.top.toStringAsFixed(1)} '
          'padB=${mq.padding.bottom.toStringAsFixed(1)} '
          'padL=${mq.padding.left.toStringAsFixed(1)} '
          'padR=${mq.padding.right.toStringAsFixed(1)} '
          'vpT=${mq.viewPadding.top.toStringAsFixed(1)} '
          'vpB=${mq.viewPadding.bottom.toStringAsFixed(1)} '
          'vpL=${mq.viewPadding.left.toStringAsFixed(1)} '
          'vpR=${mq.viewPadding.right.toStringAsFixed(1)}',
        );
      }
    }
    // 只在屏幕尺寸真的变了（旋转/分屏）时遮罩；
    // 键盘弹出只改 viewInsets，不改尺寸，不能触发。
    final view = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
    final physical = view?.physicalSize;
    if (physical != null) {
      final previous = _lastMetricsSize;
      _lastMetricsSize = physical;
      // 只有「横竖方向真的变了」才盖遮罩。
      // 之前按“尺寸变了”判断，键盘/系统栏变化也会触发，
      // 于是每收一次键盘都整屏铺一层纸色 → 又卡又闪。
      if (previous != null) {
        final wasLandscape = previous.width > previous.height;
        final isLandscape = physical.width > physical.height;
        if (wasLandscape == isLandscape) {
          return;
        }
      } else {
        return;
      }
    }
    setState(() => _rotating = true);
    _rotateTimer?.cancel();
    unawaited(_loadSideInsets());
    _rotateTimer = Timer(const Duration(milliseconds: 320), () {
      if (mounted) {
        setState(() => _rotating = false);
      }
    });
  }

  /// 阅读页纸张（背景色/背景图），来自本地设置。
  ReaderPaper _paper = ReaderPaper.load();

  /// 上下模式的边界拉动（上下共用一套阻尼/回弹/切章逻辑）。
  late final ChapterBoundaryPull _vPull;
  late final ChapterBoundaryPullPhysics _vPullPhysics;

  /// 最近一次 buildLoadedScreen 的 context（位于 BlocProvider 内），
  /// 音量键/边界回调用它取 bloc 和本地化文案。
  BuildContext? _blocContext;

  bool _paperPrecached = false;

  /// 诊断计数：区分「外层 setState」和「bloc 状态事件」两种重建来源。
  int _buildTick = 0;
  int _blocTick = 0;

  /// 正文内容缓存：父级重建（键盘 insets 变化等）时不必重新构建整棵正文树。
  Widget? _bodyCache;
  Object? _bodyCacheKey;
  var _selectionKey = GlobalKey<TapAwareSelectionState>();

  /// 当前 _selectionKey 对应的「章节+方向」。切章/切方向时必须换新 key，
  /// 否则 SelectionArea/TapAwareSelection 的状态（选区、AbsorbPointer、
  /// 手势识别器）会跟着 GlobalKey 复用到新内容上，表现成切方向后滑不动。
  String _selectionContext = '';
  var _hasTextSelection = false;
  final GlobalKey _bgKey = GlobalKey();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of<void>(context);
    if (route != _ttsRoute) {
      if (_ttsRoute != null) {
        appRouteObserver.unsubscribe(this);
      }
      _ttsRoute = route;
      if (route != null) {
        appRouteObserver.subscribe(this, route);
      }
      }
    if (!_paperPrecached) {
      _paperPrecached = true;
      // 放到首帧之后再解码，避免和首帧抢时间（进入时那 562ms 的空档）
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _precachePaper();
          _refreshImageLuminance();
        }
      });
    }
  }

  bool _systemBarsHidden = false;

  /// 阅读时隐藏 Android 的状态栏和导航栏（任务栏），从屏幕边缘滑动可暂时呼出。
  void _hideSystemBars() {
    if (!isAndroid) {
      return;
    }
    _systemBarsHidden = true;
    unawaited(
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
    );
  }

  void _showSystemBars() {
    if (!_systemBarsHidden) {
      return;
    }
    _systemBarsHidden = false;
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  }

  @override
  void didPush() {
    _hideSystemBars();
    TtsOverlayController.setMode(TtsOverlayMode.reader);
  }

  @override
  void didPushNext() {
    // 弹窗和底部面板不会推动本页的 secondaryAnimation；只有真正换到
    // 别的页面时才恢复系统栏。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final covering = _ttsRoute?.secondaryAnimation?.status;
      if (mounted &&
          covering != null &&
          covering != AnimationStatus.dismissed) {
        _showSystemBars();
      }
    });
    TtsOverlayController.setMode(TtsOverlayMode.hidden);
  }

  @override
  void didPopNext() {
    _hideSystemBars();
    TtsOverlayController.setMode(TtsOverlayMode.reader);
  }

  @override
  void didPop() {
    TtsOverlayController.setMode(TtsOverlayMode.hidden);
    unawaited(_handleReaderExit());
  }

  /// 进入阅读页前先把纸张背景图解码好，避免「先底色后贴图」的闪动。
  void _precachePaper() {
    final ImageProvider<Object>? image = switch (_paper.mode) {
      ReaderPaperMode.builtin => AssetImage(
          builtinPaperById(_paper.builtin)?.cover ??
              builtinPapers.first.cover,
        ),
      ReaderPaperMode.image => _paper.imagePath == null
          ? null
          : FileImage(File(_paper.imagePath!)),
      _ => null,
    };
    if (image == null) {
      return;
    }
    precacheImage(image, context).catchError((Object _) {});
  }

  /// 自定义图片：进入阅读页时按实际图片重算一次亮度，
  /// 避免旧图片没有保存亮度导致「自动反色」判断反了。
  Future<void> _refreshImageLuminance() async {
    final path = _paper.imagePath;
    if (_paper.mode != ReaderPaperMode.image || path == null) {
      return;
    }
    final stats = await paperImageStats(path);
    final isDark = stats.luminance < 0.45;
    if (isDark == _paper.imageIsDark &&
        colorToArgb32(_paper.imageColor) == colorToArgb32(stats.color)) {
      return;
    }
    final next = _paper.copyWith(imageIsDark: isDark, imageColor: stats.color);
    if (!mounted) {
      return;
    }
    setState(() => _paper = next);
    unawaited(next.save());
  }

  /// 诊断用：记录进入阅读页后的前几帧。
  int _enterFrame = 0;
  bool _enterLogged = false;

  /// 保存纸张设置并立即刷新阅读页。
  void _updatePaper(ReaderPaper paper) {
    setState(() => _paper = paper);
    unawaited(paper.save());
  }

  /// 章节边界翻页的节流，避免一次滑动触发多次切章。
  DateTime? _lastBoundaryAt;

  /// 左右翻页的页码信息，用于底部进度条。
  int _pageIndex = 0;
  int _pageCount = 0;

  /// 阅读记录（独立于阅读进度 ChapterRecord）。
  int? _historyUserId;
  Timer? _historyTimer;
  String _historySignature = '';
  int _historyChapterId = 0;
  String _historyChapterTitle = '';
  int _historyPage = 0;
  int _historyPageCount = 0;
  double _historyProgress = 0;
  bool _historyHorizontal = true;
  bool _historyExiting = false;

  /// 进入当前模式时用的位置（用于判断用户是否移动过）。
  ReadPosition? _modeEnterPosition;

  /// 本会话里每章的点赞状态（以站点页面为准，按章记忆）。
  final Map<int, ({int? count, bool liked})> _likeStates = {};

  /// 首行缩进处理后的内容缓存（每章 + 开关组合一次）。
  int? _contentCacheSource;
  bool? _contentCacheIndent;
  bool? _contentCacheVertical;
  ChapterContent? _contentCache;

  /// 首行缩进、卷名页、直排标点处理后的内容（同一章只算一次）。
  ChapterContent _preparedContent(
    ChapterDetail detail, {
    required ReaderSettings settings,
  }) {
    final content = detail.content;
    final indent = settings.firstLineIndent;
    final vertical = settings.isVerticalWriting;
    final source = identityHashCode(content);
    if (_contentCacheSource == source &&
        _contentCacheIndent == indent &&
        _contentCacheVertical == vertical &&
        _contentCache != null) {
      return _contentCache!;
    }
    var prepared = applyFirstLineIndent(content, indent);
    // 卷名只在每卷第一章前单独占一页，其余章节不显示。
    prepared = isFirstChapterOfVolume(detail.volumes, detail.chapterId)
        ? applyVolumeTitlePage(prepared)
        : hideVolumeTitle(prepared);
    if (vertical) {
      prepared = applyVerticalPunctuation(prepared);
    }
    _contentCacheSource = source;
    _contentCacheIndent = indent;
    _contentCacheVertical = vertical;
    _contentCache = prepared;
    return prepared;
  }

  /// 文内搜索高亮使用“应用 UI 主题色”，不是阅读纸张色。
  Color _searchHighlightColor(BuildContext context) {
    final seed = context.read<AppThemeCubit>().state.themeColor;
    final scheme = ColorScheme.fromSeed(
      seedColor: Color(seed),
      brightness: Theme.of(context).brightness,
    );
    return scheme.primary.withValues(alpha: 0.28);
  }

  /// 清除文内搜索高亮。正文/分页缓存 key 已包含高亮状态，清理后重建即可。
  void _clearSearchHighlight() {
    if (_searchHighlight == null) {
      return;
    }
    setState(() => _searchHighlight = null);
  }

  /// 每章一个 key：AnimatedSwitcher 过渡期间新旧两章会同时在树上，
  /// 共用一个 GlobalKey 会触发「Multiple widgets used the same GlobalKey」，
  /// 表现就是页数/内容串到上一章。
  /// 每个阅读模式上次离开时的位置：来回切模式时直接复用，避免重复换算产生漂移。
  final Map<String, ReadPosition> _modePositions = {};

  final Map<int, GlobalKey<ChapterContentHorizontalState>> _horizontalKeys = {};
  final Map<int, GlobalKey<ChapterContentScrollState>> _scrollKeys = {};

  /// 上下滚动模式的章节进度（0~1）。
  ///
  /// 滚动时变化很频繁，只通知进度条自己；不能用 setState，否则每滚一点
  /// 都会重建整个阅读页。
  final _verticalProgress = ValueNotifier<double>(0);

  /// 拖动竖向进度条后短暂忽略滚动回传的进度，避免滑块被拉回原处。
  DateTime? _suppressVerticalProgress;

  GlobalKey<ChapterContentScrollState> _scrollKeyFor(int chapterId) {
    if (_scrollKeys.length > 3) {
      _scrollKeys.remove(_scrollKeys.keys.first);
    }
    return _scrollKeys.putIfAbsent(
      chapterId,
      () => GlobalKey<ChapterContentScrollState>(),
    );
  }

  GlobalKey<ChapterContentHorizontalState> _keyForChapter(int chapterId) {
    if (_horizontalKeys.length > 3) {
      _horizontalKeys.remove(_horizontalKeys.keys.first);
    }
    return _horizontalKeys.putIfAbsent(
      chapterId,
      () => GlobalKey<ChapterContentHorizontalState>(),
    );
  }

  bool _volumeKeysEnabled = false;
  bool _volumeKeysSetting = false;

  /// 最近一次阅读位置：切换阅读方向时需要沿用它，
  /// 否则新组件会拿章节加载时的初始位置（章首）。
  ReadPosition? _lastPosition;
  int? _lastPositionChapterId;
  _ChapterSearchHighlight? _searchHighlight;

  Map<int, List<TextSearchRange>>? _ttsHighlights;
  int? _ttsHighlightChapterId;
  String? _lastTtsHighlightKey;
  String? _lastTtsFollowKey;

  /// 只在阅读方向切换时递增，用来通知内容组件按新位置重建滚动控制。
  int _restoreToken = 0;
  String? _lastDirectionName;

  /// ReaderScreen 自己的 context 在 BlocProvider 之上，拿不到 bloc，
  /// 所以在 buildLoadedScreen（builder context）里把 bloc 存下来给音量键用。
  ReaderScreenBloc? _blocRef;

  /// 上一次记录过的屏幕方向（用于只打一次安全区诊断日志）。
  Orientation? _loggedOrientation;

  final GlobalKey _bottomRowKey = GlobalKey();
  String _lastBottomProbe = '';

  /// 两侧真实安全区（逻辑像素）；0 表示系统没报（沉浸式）。
  double _nativeSideInset = 0;

  static const _insetsChannel = MethodChannel('com.qingnovel.masiro/files');

  Future<void> _loadSideInsets() async {
    if (!Platform.isAndroid) {
      return;
    }
    try {
      final value = await _insetsChannel
          .invokeMapMethod<String, Object?>('sideInsets');
      final left = (value?['left'] as num?)?.toDouble() ?? 0;
      final right = (value?['right'] as num?)?.toDouble() ?? 0;
      if (!mounted) {
        return;
      }
      final dpr = MediaQuery.of(context).devicePixelRatio;
      final inset = (left > right ? left : right) / dpr;
      if (mounted && inset.isFinite) {
        setState(() => _nativeSideInset = inset);
      }
    } catch (_) {
      // 拿不到就用兜底
    }
  }

  void _onReaderFontChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onPaperChanged() {
    if (!mounted) {
      return;
    }
    // 纸张设置任何一项变化（包括纯色颜色/文字颜色）都要立刻重绘，
    // 否则悬浮按钮、顶栏底栏颜色要等收 HUD 才更新。
    setState(() => _paper = ReaderPaper.load());
  }

  @override
  void initState() {
    super.initState();
    _vPull = ChapterBoundaryPull(
      vsync: this,
      onCommitted: _handleVerticalBoundary,
      onInvalid: _handleVerticalBoundary,
    );
    _vPullPhysics = ChapterBoundaryPullPhysics(
      parent: const ClampingScrollPhysics(),
      pull: _vPull,
    );
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    KeyboardNavigation.addPageHandler(_onPageKey);
    ReaderTtsService.instance.addListener(_onTtsStateChanged);
    TtsOverlayController.setMode(TtsOverlayMode.reader);
    _pendingInitialTtsPage = widget.initialTtsPageIndex;
    if (ReaderTtsService.instance.isActive) {
      _lastTtsChapterSeen = null;
      _ensureTtsPageTimer();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onTtsStateChanged();
      });
    }
    WidgetsBinding.instance.addObserver(this);
    // 纸张设置（模糊/灰度等）一改就重绘，不必等翻页
    readerPaperRevision.addListener(_onPaperChanged);
    readerFontFamilyNotifier.addListener(_onReaderFontChanged);
    // 字体（系统/导入）应用
    final prefs = PreferencesRepository();
    readerFontFamilyNotifier.value = prefs.readerFontFamily;
    unawaited(loadCustomReaderFont(prefs));
    unawaited(_loadSideInsets());
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().i(
        'reader-enter: initState build=$_readerBuildTag '
        'paper=${_paper.mode.name} '
        'dark=${_paper.dark} image=${_paper.imagePath ?? '-'}',
      );
    }
  }

  /// 键盘操作：方向键、PageUp/PageDown 翻页（见 [arrowKeyTurnsNext]），
  /// Enter/空格呼出顶栏底栏并把焦点放进去，此后方向键在栏内移动；Esc 收起。
  bool _onPageKey(KeyEvent event) {
    if (!mounted) {
      return false;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed) {
      return false;
    }
    final state = _blocRef?.state;
    // 设置页/搜索/弹窗等不是当前路由时不抢按键。
    final route = ModalRoute.of(context);
    if (state is! ReaderScreenLoadedState ||
        (route != null && !route.isCurrent)) {
      return false;
    }
    // 正在输入时让方向键移动光标，不翻页。
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext?.findAncestorStateOfType<EditableTextState>() != null) {
      return false;
    }
    final detail = state.chapterDetail;
    // 付费、等级不足等提示页没有正文可翻，按钮走通用导航。
    final hasPages = detail.paymentInfo == null &&
        detail.content.elements.isNotEmpty;
    final onControl = KeyboardNavigation.hasFocusedControl &&
        (state.isHudVisible || !hasPages);
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.escape) {
      // 选中文字时交给返回逻辑先取消选中。
      if (!state.isHudVisible || _hasTextSelection) {
        return false;
      }
      if (event is KeyDownEvent) {
        FocusManager.instance.primaryFocus?.unfocus();
        _blocRef?.add(ReaderScreenHudToggled());
      }
      return true;
    }
    // 电子阅读器的翻页键送来的是 PageUp/PageDown 或「上一项/下一项」。
    if (key == LogicalKeyboardKey.pageDown ||
        key == LogicalKeyboardKey.pageUp ||
        key == LogicalKeyboardKey.navigateNext ||
        key == LogicalKeyboardKey.navigatePrevious) {
      if (!hasPages) {
        return false;
      }
      _turnByKey(
        key == LogicalKeyboardKey.pageDown ||
            key == LogicalKeyboardKey.navigateNext,
        fraction: 0.9,
      );
      return true;
    }
    if (onControl) {
      return false;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.space) {
      if (event is KeyDownEvent) {
        unawaited(_openHudByKeyboard(state));
      }
      return true;
    }
    final next = arrowKeyTurnsNext(
      key,
      rightToLeft: state.readerSettings.direction.isRightToLeft,
    );
    if (next == null || !hasPages) {
      return false;
    }
    _onVolumeKey(next);
    return true;
  }

  Future<void> _openHudByKeyboard(ReaderScreenLoadedState state) async {
    final bloc = _blocRef;
    if (bloc == null) {
      return;
    }
    if (!state.isHudVisible) {
      bloc.add(ReaderScreenHudToggled());
      await bloc.stream.firstWhere(
        (next) => next is! ReaderScreenLoadedState || next.isHudVisible,
        orElse: () => state,
      );
    }
    if (!mounted) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        KeyboardNavigation.focusFirstIn<TopBar>();
      }
    });
  }

  /// 部分平台把音量键转成逻辑键时的兜底。
  bool _onHardwareKey(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return false;
    }
    final key = event.logicalKey;
    if (!_volumeKeysEnabled) {
      return false;
    }
    if (key == LogicalKeyboardKey.audioVolumeUp) {
      _onVolumeKey(false);
      return true;
    }
    if (key == LogicalKeyboardKey.audioVolumeDown) {
      _onVolumeKey(true);
      return true;
    }
    return false;
  }

  /// 设置里的「音量键翻页」变化时订阅/退订原生音量事件。
  /// TTS 播放/暂停期间必须让音量键回到系统媒体音量，不能拦截成翻页。
  void _applyVolumeKeys(bool enabled) {
    _volumeKeysSetting = enabled;
    final shouldEnable = enabled && !ReaderTtsService.instance.isActive;
    if (_volumeKeysEnabled == shouldEnable) {
      return;
    }
    _volumeKeysEnabled = shouldEnable;
    if (shouldEnable) {
      VolumeKeys.attach(
        onVolumeUp: () => _onVolumeKey(false),
        onVolumeDown: () => _onVolumeKey(true),
      );
    } else {
      VolumeKeys.detach();
    }
  }

  void _trackReadingHistory(ReaderScreenLoadedState state) {
    final chapterId = state.chapterDetail.chapterId;
    if (_historyChapterId != chapterId) {
      _historyChapterId = chapterId;
      _historyChapterTitle = state.chapterDetail.title;
      _historyPage = 0;
      _historyPageCount = 0;
      _historyProgress = 0;
      _historyHorizontal = state.readerSettings.direction.isHorizontal;
      _historySignature = '';
    }
    _scheduleHistoryWrite(state);
  }

  void _scheduleHistoryWrite(ReaderScreenLoadedState state) {
    if (_historyChapterId <= 0) {
      return;
    }
    final horizontal = state.readerSettings.direction.isHorizontal;
    _historyHorizontal = horizontal;
    final page = horizontal ? _historyPage : 0;
    final pageCount = horizontal ? _historyPageCount : 0;
    final progress = _historyProgress.clamp(0.0, 1.0).toDouble();
    final signature = '$_historyChapterId|$_historyChapterTitle|$page|'
        '$pageCount|${progress.toStringAsFixed(4)}|$horizontal';
    if (signature == _historySignature) {
      return;
    }
    _historySignature = signature;
    _historyTimer?.cancel();
    _historyTimer = Timer(const Duration(milliseconds: 400), () {
      unawaited(_writeReadingHistory());
    });
  }

  Future<int> _historyUserIdValue() async {
    final cached = _historyUserId;
    if (cached != null) {
      return cached;
    }
    try {
      final user = await getIt<UserRepository>().getCurrentUser();
      final userId = user?.userId ?? defaultUserId;
      _historyUserId = userId;
      return userId;
    } catch (error) {
      if (getIt.isRegistered<Logger>()) {
        getIt<Logger>().w('read current user for history failed: $error');
      }
      _historyUserId = defaultUserId;
      return defaultUserId;
    }
  }

  Future<void> _writeReadingHistory() async {
    if (_historySignature.isEmpty || _historyChapterId <= 0) {
      return;
    }
    try {
      final userId = await _historyUserIdValue();
      await HistoryRepository().recordReading(
        userId: userId,
        novelId: widget.novelId,
        chapterId: _historyChapterId,
        chapterTitle: _historyChapterTitle,
        horizontal: _historyHorizontal,
        page: _historyPage,
        pageCount: _historyPageCount,
        progress: _historyProgress,
        novelTitle: widget.novelTitle,
        coverUrl: widget.coverUrl,
      );
      HomeWidgetService.instance.scheduleUpdate();
    } catch (error) {
      if (getIt.isRegistered<Logger>()) {
        getIt<Logger>().w('record reading history failed: $error');
      }
    }
  }

  Future<void> _handleReaderExit() async {
    if (_ttsExitHandled) return;
    _ttsExitHandled = true;
    final service = ReaderTtsService.instance;
    if (service.isActive && service.playAfterLeavingReader) {
      TtsLog.i('reader exit: keep TTS, switch overlay to background');
      TtsOverlayController.setMode(TtsOverlayMode.background);
      return;
    }
    TtsOverlayController.setMode(TtsOverlayMode.hidden);
    if (service.isActive && service.activeNovelId == widget.novelId) {
      TtsLog.i('reader exit: stopping TTS');
      await service.stop();
    }
  }

  void _ensureTtsPageTimer() {
    if (_ttsPageTimer != null) return;
    _ttsPageTimer = Timer.periodic(
      const Duration(milliseconds: 120),
      (_) => _followTtsPageByTime(),
    );
  }

  void _followTtsPageByTime() {
    final state = _blocRef?.state;
    if (!mounted || state is! ReaderScreenLoadedState) return;
    final tts = ReaderTtsService.instance;
    if (!tts.isActive || tts.isPaused || _ttsFollowPaused || tts.isJumping) {
      return;
    }
    if (!tts.isCurrentChapter(
      novelId: widget.novelId,
      chapterId: state.chapterDetail.chapterId,
    )) {
      return;
    }
    if (!state.readerSettings.direction.isHorizontal) return;
    final segment = tts.currentSegment;
    final duration = tts.playbackDuration;
    if (segment == null || duration == null || duration <= Duration.zero) {
      return;
    }
    final boundaries = _horizontalKeys[state.chapterDetail.chapterId]
            ?.currentState
            ?.ttsPageBoundaries() ??
        const <TtsPageBoundary>[];
    if (boundaries.isEmpty) return;
    final segmentKey =
        '${segment.blockIndex}:${segment.startOffset}:${segment.endOffset}';
    if (segmentKey != _ttsFollowedSegment) {
      _ttsFollowedSegment = segmentKey;
      _ttsFiredPages.clear();
    }
    var startPage = 0;
    for (final boundary in boundaries) {
      if (boundary.elementIndex < segment.blockIndex ||
          (boundary.elementIndex == segment.blockIndex &&
              boundary.characterIndex <= segment.startOffset)) {
        startPage = boundary.pageIndex;
      } else {
        break;
      }
    }
    final length = segment.endOffset - segment.startOffset;
    if (length <= 0) return;
    final position = tts.playbackPosition;
    for (final boundary in boundaries) {
      if (boundary.pageIndex <= startPage) continue;
      if (boundary.elementIndex != segment.blockIndex) continue;
      if (boundary.characterIndex <= segment.startOffset ||
          boundary.characterIndex >= segment.endOffset) {
        continue;
      }
      final key =
          '${boundary.pageIndex}:${boundary.elementIndex}:${boundary.characterIndex}';
      if (_ttsFiredPages.contains(key)) continue;
      final ratio = (boundary.characterIndex - segment.startOffset) / length;
      final target = Duration(
        microseconds: (duration.inMicroseconds * ratio).round(),
      );
      if (position >= target) {
        _ttsFiredPages.add(key);
        tts.updateCurrentTtsPosition(
          ReadPosition(
            elementIndex: segment.blockIndex,
            elementTopOffset: 0,
            elementCharacterIndex: segment.startOffset,
            articleCharacterIndex: segment.startOffset,
          ),
          pageIndex: boundary.pageIndex,
        );
        _horizontalKeys[state.chapterDetail.chapterId]
            ?.currentState
            ?.revealPage(boundary.pageIndex);
      }
    }
  }

  void _onTtsManualBrowse() {
    if (!ReaderTtsService.instance.isActive) return;
    if (!_ttsFollowPaused) {
      TtsLog.i('follow paused by user browse');
    }
    _ttsFollowPaused = true;
  }

  void _onTtsStateChanged() {
    if (!mounted) {
      return;
    }
    final service = ReaderTtsService.instance;
    final active = service.isActive;
    if (active && !_ttsWasActive) {
      _ttsFollowPaused = false;
      _ttsFiredPages.clear();
      _ttsFollowedSegment = null;
    }
    _ttsWasActive = active;
    _applyVolumeKeys(_volumeKeysSetting);
    _syncTtsHighlight();
    if (service.isActive) {
      _ensureTtsPageTimer();
      final active = service.activeChapterId;
      if (active != null &&
          service.activeNovelId == widget.novelId &&
          active != _lastTtsChapterSeen) {
        _lastTtsChapterSeen = active;
        final state = _blocRef?.state;
        if (state is ReaderScreenLoadedState &&
            state.chapterDetail.chapterId != active) {
          _blocRef?.add(
            ReaderScreenChapterNavigated(
              chapterId: active,
              startAtBeginning: true,
            ),
          );
        } else if (state is! ReaderScreenLoadedState) {
          _pendingTtsChapter = active;
        }
      }
    } else {
      _ttsPageTimer?.cancel();
      _ttsPageTimer = null;
      _lastTtsChapterSeen = null;
      _pendingTtsChapter = null;
      _ttsFiredPages.clear();
      _ttsFollowedSegment = null;
    }
  }

  /// 把 TTS 当前句段同步到正文高亮，并在换句时自动翻页/滚动。
  void _syncTtsHighlight() {
    final state = _blocRef?.state;
    if (state is! ReaderScreenLoadedState) return;
    final tts = ReaderTtsService.instance;
    final chapterId = state.chapterDetail.chapterId;
    final segment = tts.isActive &&
            tts.isCurrentChapter(
              novelId: widget.novelId,
              chapterId: chapterId,
            )
        ? tts.currentSegment
        : null;
    if (segment == null) {
      if (_ttsHighlights != null) {
        setState(() {
          _ttsHighlights = null;
          _lastTtsHighlightKey = null;
          _lastTtsFollowKey = null;
        });
      }
      return;
    }
    final key = '${segment.blockIndex}:${segment.startOffset}:${segment.endOffset}';
    _ttsHighlightChapterId = chapterId;
    if (key == _lastTtsHighlightKey) return;
    setState(() {
      _lastTtsHighlightKey = key;
      _ttsHighlights = <int, List<TextSearchRange>>{
        segment.blockIndex: <TextSearchRange>[
          TextSearchRange(
            start: segment.startOffset,
            end: segment.endOffset,
          ),
        ],
      };
    });
    if (tts.isPaused ||
        key == _lastTtsFollowKey ||
        _ttsFollowPaused ||
        tts.isJumping) {
      return;
    }
    _lastTtsFollowKey = key;
    final position = ReadPosition(
      elementIndex: segment.blockIndex,
      elementTopOffset: 0,
      elementCharacterIndex: segment.startOffset,
      articleCharacterIndex: segment.startOffset,
    );
    final horizontal = state.readerSettings.direction.isHorizontal;
    if (horizontal) {
      final page = _horizontalKeys[chapterId]
          ?.currentState
          ?.pageIndexForPosition(position);
      if (page != null) {
        tts.updateCurrentTtsPosition(position, pageIndex: page);
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (horizontal) {
        final pageIndex = segment.pageIndex;
        if (pageIndex != null) {
          _horizontalKeys[chapterId]
              ?.currentState
              ?.revealPage(pageIndex);
        } else {
          _horizontalKeys[chapterId]
              ?.currentState
              ?.revealPosition(position);
        }
      } else {
        _scrollKeys[chapterId]?.currentState?.revealPosition(position);
      }
    });
  }

  /// 每章一份章末评论，翻走再翻回来不用重新载入。
  final _endCommentsBlocs = <int, CommentsScreenBloc>{};

  CommentsScreenBloc _endCommentsBloc(int chapterId) => _endCommentsBlocs
      .putIfAbsent(chapterId, () => CommentsScreenBloc(chapterId: chapterId));

  void _closeEndComments(ReaderScreenBloc bloc) {
    final state = bloc.state;
    if (state is! ReaderScreenLoadedState) {
      return;
    }
    bloc.add(
      ReaderScreenSettingsChanged(
        settings: state.readerSettings.copyWith(showEndComments: false),
      ),
    );
    context.localizations().readerEndCommentsClosed.toast();
  }

  @override
  void dispose() {
    _showSystemBars();
    for (final bloc in _endCommentsBlocs.values) {
      unawaited(bloc.close());
    }
    appRouteObserver.unsubscribe(this);
    _ttsPageTimer?.cancel();
    unawaited(_handleReaderExit());
    ReaderTtsService.instance.removeListener(_onTtsStateChanged);
    _einkFlash.dispose();
    _historyTimer?.cancel();
    if (_historySignature.isNotEmpty) {
      unawaited(_writeReadingHistory());
    }
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    KeyboardNavigation.removePageHandler(_onPageKey);
    VolumeKeys.detach();
    WidgetsBinding.instance.removeObserver(this);
    _rotateTimer?.cancel();
    readerPaperRevision.removeListener(_onPaperChanged);
    readerFontFamilyNotifier.removeListener(_onReaderFontChanged);
    _vPull.dispose();
    _verticalProgress.dispose();
    super.dispose();
  }

  /// 音量键：上=上一页，下=下一页（左右与上下模式都支持）。
  void _onVolumeKey(bool next) => _turnByKey(next);

  /// 左右模式翻一页；上下模式滚动 [fraction] 屏。
  void _turnByKey(bool next, {double fraction = 1 / 3}) {
    final state = _blocRef?.state;
    if (state is! ReaderScreenLoadedState) {
      return;
    }
    final chapterId = state.chapterDetail.chapterId;
    if (state.readerSettings.direction.isHorizontal) {
      _keyForChapter(chapterId).currentState?.turnPage(next, edge: true);
    } else {
      _scrollKeyFor(chapterId).currentState?.scrollByPage(
            next,
            fraction: fraction,
          );
    }
  }

  /// 纸张生效时，把整个页面的 surface / 文字色都换掉，
  /// 这样顶栏、底栏、状态栏区域都跟纸张一致。
  ThemeData _paperTheme(BuildContext context) {
    final base = Theme.of(context);
    if (!_paper.hasBackground && _paper.autoTextColor) {
      return base;
    }
    final surface = _paper.surfaceColor(context);
    final foreground = _paper.effectiveTextColor(context);
    return base.copyWith(
      // 有背景图时不要给整页铺底色：那是进页时闪一下的来源
      scaffoldBackgroundColor:
          _paper.hasBackground ? Colors.transparent : surface,
      colorScheme: base.colorScheme.copyWith(
        surface: surface,
        surfaceContainer: surface,
        surfaceContainerHigh: surface,
        surfaceContainerHighest: surface,
        onSurface: foreground,
        onSurfaceVariant: foreground,
      ),
      textTheme: base.textTheme.apply(
        bodyColor: foreground,
        displayColor: foreground,
      ),
      iconTheme: base.iconTheme.copyWith(color: foreground),
      appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: surface,
        foregroundColor: foreground,
      ),
      dividerColor: foreground.withValues(alpha: 0.2),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => ReaderScreenBloc(novelId: widget.novelId)
        ..add(
          ReaderScreenChapterDetailRequested(
            chapterId: widget.chapterId,
          ),
        ),
      child: BlocBuilder<ReaderScreenBloc, ReaderScreenState>(
        buildWhen: (previous, current) =>
            _readerShell(previous) != _readerShell(current),
        builder: (context, state) {
          switch (_readerShell(state)) {
            case _ReaderShell.loading:
              return const _ReaderLoadingPage();
            case _ReaderShell.paywall:
              final loaded = state as ReaderScreenLoadedState;
              return ChapterPaywallView(
                novelId: widget.novelId,
                chapterId: widget.chapterId,
                detail: loaded.chapterDetail,
              );
            case _ReaderShell.reader:
              return _buildReaderPage(context);
          }
        },
      ),
    );
  }

  void _syncTtsOverlayStyle(BuildContext context) {
    final hasBackground = _paper.hasBackground;
    TtsOverlayController.updateStyle(
      TtsOverlayStyle(
        backgroundColor:
            hasBackground ? _paper.barColor(context) : _paper.surfaceColor(context),
        foregroundColor: hasBackground
            ? _paper.barForeground(context)
            : _paper.effectiveTextColor(context),
      ),
    );
  }

  Widget _buildReaderPage(BuildContext context) {
    if (!_enterLogged && getIt.isRegistered<Logger>()) {
      _enterFrame++;
      final media = MediaQuery.maybeOf(context);
      final surface = _paper.surfaceColor(context);
      getIt<Logger>().i(
        'reader-enter: build#$_enterFrame '
        'paper=${_paper.mode.name} dark=${_paper.dark} '
        'surface=${colorToArgb32(surface).toRadixString(16)} '
        'themeScaffold='
        '${colorToArgb32(Theme.of(context).scaffoldBackgroundColor).toRadixString(16)} '
        'brightness=${Theme.of(context).brightness.name} '
        'size=${media?.size} padding=${media?.padding}',
      );
      if (_enterFrame >= 5) {
        _enterLogged = true;
      }
    }
    _syncTtsOverlayStyle(context);
    final theme = _paperTheme(context);
    _buildTick++;
    // 日志是同步写文件，正式版不能在每次重建时写。
    if (showDebugTools && getIt.isRegistered<Logger>()) {
      getIt<Logger>().i('reader-frame: outer=$_buildTick bloc=$_blocTick');
    }
    if (showDebugTools) {
      final mq = MediaQuery.of(context);
      getIt<Logger>().i(
        'reader-outer-media: w=${mq.size.width.toStringAsFixed(0)} '
        'h=${mq.size.height.toStringAsFixed(0)} '
        'land=${mq.orientation == Orientation.landscape}',
      );
    }
    return RepaintBoundary(
      child: Theme(
      data: theme,
      child: Scaffold(
        // 键盘弹出/收起时不要压缩阅读页：否则每开关一次键盘都会触发
        // 重新分页（整章重排），表现为「收起输入法很卡」。
        // 需要键盘避让的弹窗（文内搜索等）自己处理 viewInsets。
        resizeToAvoidBottomInset: false,
        // 有纸张背景图时不要底色：底色会在图片绘制前露出来（就是那次闪屏）。
        // 图片由 ReaderBackground 直接铺满，Scaffold 保持透明即可。
        backgroundColor: _paper.hasBackground
            ? Colors.transparent
            : theme.scaffoldBackgroundColor,
        body: Stack(
          children: [
            KeyedSubtree(
              key: _bgKey,
              child: ReaderBackground(paper: _paper),
            ),
            PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, result) {
              if (didPop) {
                return;
              }
              // 选中文字时，返回键先取消选中，不退出阅读页
              if (_hasTextSelection) {
                _selectionKey.currentState?.clearSelection();
                return;
              }
              unawaited(_confirmExit(context));
            },
            child: BlocBuilder<ReaderScreenBloc, ReaderScreenState>(
              builder: (context, state) {
                _blocTick++;
                switch (state) {
                  case ReaderScreenInitialState():
                    return const Center(child: AppLoadingIndicator());
                  case ReaderScreenErrorState():
                    return buildReaderError(context, state);
                  case ReaderScreenLoadedState():
                    return buildLoadedScreen(context, state);
                }
              },
            ),
          ),
            // 翻页时整屏页边阴影（在顶栏/底栏之上）
            const Positioned.fill(child: PageEdgeShadow()),
            // 阅读页内悬浮条；退出后续播由根层背景悬浮条承接。
            const Positioned.fill(child: TtsFloatingControl()),
            // 旋转过程中盖一层纸张色，避免动画期间露出灰底（放最上层）
            if (_rotating)
              Positioned.fill(
                child: IgnorePointer(
                  child: ColoredBox(color: _paper.surfaceColor(context)),
                ),
              ),
            Positioned.fill(
              child: IgnorePointer(
                child: ValueListenableBuilder<Color?>(
                  valueListenable: _einkFlash.overlay,
                  builder: (context, color, child) {
                    if (color == null) {
                      return const SizedBox.shrink();
                    }
                    return ColoredBox(color: color);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  /// 阅读设置面板。
  ///
  /// 不用 `showModalBottomSheet`：它会把打开时的 Theme 捕获下来，
  /// 切换夜间模式后面板不会跟着变（要关掉重开）。这里用
  /// `showGeneralDialog`，面板主题始终取当前 MaterialApp 的 Theme。
  void _showSettingsSheet(
    BuildContext context,
    ReaderScreenBloc bloc,
    ReaderScreenLoadedState state,
  ) {
    if (showDebugTools && getIt.isRegistered<Logger>()) {
      getIt<Logger>().i('reader-settings: panel opened');
    }
    unawaited(
      showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'reader-settings',
        barrierColor: Colors.black54,
        transitionDuration: motionDuration(
          context,
          const Duration(milliseconds: 240),
        ),
        pageBuilder: (dialogContext, animation, secondaryAnimation) {
          final theme = Theme.of(dialogContext);
          final bottomInset = MediaQuery.viewPaddingOf(dialogContext).bottom;
          return Align(
            alignment: Alignment.bottomCenter,
            // 横屏时面板避让左右安全区
            child: Padding(
              padding: EdgeInsets.only(
                left: MediaQuery.paddingOf(dialogContext).left,
                right: MediaQuery.paddingOf(dialogContext).right,
              ),
              child: Material(
              color: theme.colorScheme.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  // 与之前 showModalBottomSheet 的默认高度一致（9/16 屏高）
                  maxHeight: MediaQuery.sizeOf(dialogContext).height * 9 / 16,
                ),
                child: _ReaderSettingsPanel(
                  bloc: bloc,
                  fontSize: state.fontSize,
                  settings: state.readerSettings,
                  paper: _paper,
                  onPaperChanged: _updatePaper,
                  bottomInset: bottomInset,
                ),
              ),
            ),
            ),
          );
        },
        transitionBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          );
        },
      ).then((_) {
        if (showDebugTools && getIt.isRegistered<Logger>()) {
          getIt<Logger>().i('reader-settings: panel closed');
        }
      }),
    );
  }

  Future<void> _retryCurrentChapter(BuildContext context) async {
    final bloc = context.read<ReaderScreenBloc>();
    final target = bloc.lastRequestedChapterId;
    bloc.add(
      ReaderScreenChapterDetailRequested(
        chapterId: target > 0 ? target : widget.chapterId,
      ),
    );
  }

  /// 阅读页的错误页：透明覆盖在纸张/图片背景上，居中显示，支持下拉重试。
  Widget _buildReaderMessage(
    BuildContext context, {
    required String message,
  }) {
    // 刷新头和错误内容都避让顶部安全区；背景仍由外层 ReaderBackground 铺满。
    return SafeArea(
      top: true,
      left: false,
      right: false,
      bottom: false,
      child: Stack(
        children: [
          EasyRefresh(
            header: classicHeader(context),
            onRefresh: () => _retryCurrentChapter(context),
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 40),
                      child: Text(
                        message,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // 错误页没有顶栏，桌面端又没有系统返回键，必须自带返回按钮。
          Align(
            alignment: AlignmentDirectional.topStart,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: BackButton(
                onPressed: () => unawaited(_backToPrevScreen(context)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 阅读页加载失败时可下拉重试（与首页/收藏页一致）。
  Widget buildReaderError(
    BuildContext context,
    ReaderScreenErrorState state,
  ) {
    // 失败后正文被错误页替换：把上下模式的让位/切章状态清掉，
    // 否则重试回到同一章时滚动会被一直冻住。
    _vPull.reset(notify: false);
    final localizations = context.localizations();
    final message = state.failure?.localizedMessage(localizations) ??
        localizations.errorTip;
    return _buildReaderMessage(context, message: message);
  }

  Widget buildLoadedScreen(
    BuildContext context,
    ReaderScreenLoadedState state,
  ) {
    final bloc = context.read<ReaderScreenBloc>();
    _blocRef = bloc;
    _blocContext = context;
    final mq = MediaQuery.of(context);
    if (showDebugTools && _loggedOrientation != mq.orientation) {
      _loggedOrientation = mq.orientation;
      getIt<Logger>().i(
        'reader-inset: land=${mq.orientation == Orientation.landscape} '
        'w=${mq.size.width.toStringAsFixed(0)} '
        'h=${mq.size.height.toStringAsFixed(0)} '
        'padB=${mq.padding.bottom.toStringAsFixed(1)} '
        'vpB=${mq.viewPadding.bottom.toStringAsFixed(1)}',
      );
    }
    if (showDebugTools) {
      getIt<Logger>().i(
        'reader-loaded: pageTurn=${state.readerSettings.pageTurn.name} '
        'hud=${state.isHudVisible} '
        'sel=${state.readerSettings.allowTextSelection} '
        'longPress=${state.readerSettings.longPressImage}',
      );
    }
    final chapterDetail = state.chapterDetail;
    final isHudVisible = state.isHudVisible;
    _applyVolumeKeys(state.readerSettings.volumeKeysPageTurn);
    final volumes = chapterDetail.volumes;
    final chapterId = chapterDetail.chapterId;
    final einkEnabled = PreferencesRepository().reduceMotion &&
        PreferencesRepository().einkPageFlash;
    final previousEinkChapter = _einkLastChapterId;
    _einkLastChapterId = chapterId;
    if (previousEinkChapter != null &&
        previousEinkChapter != chapterId &&
        einkEnabled &&
        state.readerSettings.direction.isHorizontal) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _einkFlash.flash();
        }
      });
    }
    final nextChapter = getNextChapter(volumes, chapterId);
    final prevChapter = getPreviousChapter(volumes, chapterId);
    _trackReadingHistory(state);

    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    // 横屏：原生安全区优先；系统不报时用 32px 兜底（保证离开挖孔区）。
    final sideExtra = isLandscape
        ? (_nativeSideInset > 0
            ? _nativeSideInset
            : (state.readerSettings.horizontalMargin > 32
                ? state.readerSettings.horizontalMargin
                : 32.0))
        : 0.0;
    if (showDebugTools) {
      final mqNow = MediaQuery.of(context);
      final signature =
          '${mqNow.orientation.name}-${mqNow.size.width}x${mqNow.size.height}';
      if (signature != _lastBottomProbe) {
        _lastBottomProbe = signature;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final box = _bottomRowKey.currentContext?.findRenderObject();
          final rect = box is RenderBox && box.attached
              ? box.localToGlobal(Offset.zero) & box.size
              : null;
          getIt<Logger>().i(
            'bottom-row-probe: land=$isLandscape '
            'size=${mqNow.size.width.toStringAsFixed(0)}x'
            '${mqNow.size.height.toStringAsFixed(0)} '
            'padL=${mqNow.padding.left.toStringAsFixed(1)} '
            'padR=${mqNow.padding.right.toStringAsFixed(1)} '
            'native=${_nativeSideInset.toStringAsFixed(1)} '
            'sideExtra=${sideExtra.toStringAsFixed(1)} '
            'rect=$rect',
          );
        });
      }
    }
    final barColor = _paper.barColor(context);
    final statusBarLight = barColor.computeLuminance() < 0.5;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness:
            statusBarLight ? Brightness.light : Brightness.dark,
        statusBarBrightness:
            statusBarLight ? Brightness.dark : Brightness.light,
        systemNavigationBarIconBrightness:
            statusBarLight ? Brightness.light : Brightness.dark,
      ),
      child: Stack(
      children: [
        // 左右模式的页面占满整屏（安全区在页面内部留白），
        // 上下模式仍由这里避让，保持原样
        SafeArea(
          left: !state.readerSettings.direction.isHorizontal,
          top: !state.readerSettings.direction.isHorizontal,
          right: !state.readerSettings.direction.isHorizontal,
          bottom: !state.readerSettings.direction.isHorizontal,
          child: SizedBox.expand(
          child: AnimatedSwitcher(
            // 翻页动画选了「无动画」时，翻到上一章、下一章也直接切换。
            duration: state.readerSettings.direction.isHorizontal &&
                    state.readerSettings.pageTurn == ReaderPageTurn.instant
                ? Duration.zero
                : motionDuration(context, const Duration(milliseconds: 260)),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            // 过渡中的旧内容只负责淡出，绝对不能接收手势：
            // 否则换章/切方向后旧内容会挡住新内容的翻页与滚动。
            layoutBuilder: (currentChild, previousChildren) => Stack(
              alignment: Alignment.center,
              children: [
                for (final child in previousChildren)
                  IgnorePointer(child: child),
                if (currentChild != null) currentChild,
              ],
            ),
            child: KeyedSubtree(
            // 只在换章时淡入淡出。切换左右/上下方向不能做新旧内容叠放：
            // AnimatedSwitcher 过渡期间两份内容同时在树上，旧内容的翻页/滚动
            // 手势会盖住新内容，表现就是“切完方向翻不了页”，而且左右 LTR<->RTL
            // 还会复用同章的 GlobalKey 报错。
            key: ValueKey<String>('$chapterId'),
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  color: _paper.effectiveTextColor(context),
                  fontFamily: activeReaderFontFamily,
                ),
                child: _contentFor(
                  context,
                  state,
                  prevChapter?.id,
                  nextChapter?.id,
                ),
              ),
            ),
          ),
        ),
        ),
        // 创建/更新时间栏：贴在最外层，位置只由真实状态栏高度决定
        ListenableBuilder(
          listenable: ReaderTtsService.instance,
          builder: (context, _) {
            final tts = ReaderTtsService.instance;
            return TopBar(
              title: chapterDetail.title,
              isVisible: isHudVisible,
              backgroundColor: _paper.hasBackground
                  ? _paper.barColor(context)
                  : null,
              foregroundColor: _paper.hasBackground
                  ? _paper.barForeground(context)
                  : null,
              onNavigateBack: () => unawaited(_backToPrevScreen(context)),
              onTts: tts.isSupported
                  ? () => unawaited(_toggleTts(context, state))
                  : null,
              onTtsLongPress: tts.isSupported
                  ? () => context.push(RoutePath.ttsSettings)
                  : null,
              ttsActive: tts.isActive,
              onCollapse: () => _toggleHud(context),
              onSearch: () => _openChapterSearch(context, state),
              onNovelDetail: () => unawaited(_openNovelDetail(context)),
            );
          },
        ),
        // 上下滚动模式：右侧中部进度条，随顶栏底栏一起出现。
        if (!state.readerSettings.direction.isHorizontal)
          AnimatedPositioned(
            duration: motionDuration(
              context,
              const Duration(milliseconds: 300),
            ),
            curve: Curves.easeOutCubic,
            right: isHudVisible ? 8 : -48,
            top: MediaQuery.sizeOf(context).height * 0.25,
            // 横屏较矮时让开右下角的悬浮按钮。
            bottom: math.max(
              MediaQuery.sizeOf(context).height * 0.25,
              state.readerSettings.showChapterActions
                  ? _actionsBottomOffset(context, state) +
                      ChapterActionsButton.buttonSize +
                      8
                  : 0,
            ),
            child: RepaintBoundary(
              child: ValueListenableBuilder<double>(
                valueListenable: _verticalProgress,
                builder: (context, progress, _) => _VerticalScrubber(
                  visible: isHudVisible,
                  backgroundColor: barColor,
                  foregroundColor: _paper.barForeground(context),
                  progress: progress,
                  onSeek: (value) => _verticalProgress.value = value,
                  onSeekEnd: (value) {
                    _suppressVerticalProgress = DateTime.now().add(
                      const Duration(milliseconds: 600),
                    );
                    _verticalProgress.value = value;
                    _scrollKeyFor(chapterId)
                        .currentState
                        ?.seekToRatio(value);
                  },
                ),
              ),
            ),
          ),
        BottomBar(
          isVisible: isHudVisible,
          onCollapse: () => _toggleHud(context),
          backgroundColor: _paper.hasBackground
              ? _paper.barColor(context)
              : null,
          foregroundColor: _paper.hasBackground
              ? _paper.barForeground(context)
              : null,
          prevChapterId: prevChapter?.id,
          nextChapterId: nextChapter?.id,
          onNavigateTo: (targetId) {
            _lastReadChapterIdForPopResult = targetId;
            // 底栏的「上一章/下一章」按钮都从新章节第一页开始。
            bloc.add(
              ReaderScreenChapterNavigated(
                chapterId: targetId,
                startAtBeginning: true,
              ),
            );
          },
          onSettingsClicked: () {
            _showSettingsSheet(context, bloc, state);
          },
          onCommentClicked: () {
            context.push(
              RoutePath.comments,
              extra: {'chapterId': chapterId},
            );
          },
          chapterTitle: chapterDetail.title,
          pageIndex: _pageIndex,
          pageCount: _pageCount,
          showProgress: state.readerSettings.direction.isHorizontal,
          onSeek: (page) {
            _onTtsManualBrowse();
            _keyForChapter(chapterId).currentState?.seekToPage(page);
          },
          onChapterListClicked: () =>
              unawaited(_showChapterList(context, state)),
          rightToLeft: state.readerSettings.direction.isRightToLeft,
        ),
      ],
      ),
    );
  }


  /// 悬浮按钮展开后的底色：
  /// 羊皮纸/图片纸张保持米白；其他配色深色底要比栏亮、浅色底要比栏暗。
  Color _actionsItemColorFor(BuildContext context, ReaderPaper paper) {
  final paperMode = paper.mode;
  if (paperMode == ReaderPaperMode.builtin ||
      paperMode == ReaderPaperMode.image) {
    return const Color(0xFFF5EBDC);
  }
  final bar = paper.hasBackground
      ? paper.barColor(context)
      : Theme.of(context).colorScheme.surface;
  return bar.computeLuminance() < 0.5
      ? Color.lerp(bar, Colors.white, 0.24)!
      : Color.lerp(bar, Colors.black, 0.12)!;
}

Color _actionsItemForegroundColorFor(BuildContext context, ReaderPaper paper) {
  final color = _actionsItemColorFor(context, paper);
  return color.computeLuminance() < 0.5
      ? const Color(0xFFF5F5F5)
      : const Color(0xFF1F1F1F);
}

/// 翻页时要用的外层安全区：MediaQuery 报 0 时用原生读到的那侧宽度，
  /// 横屏仍拿不到就按 32 兜底（与底栏的避让策略一致）。
  EdgeInsets _safeLandscape = EdgeInsets.zero;
  EdgeInsets _safePortrait = EdgeInsets.zero;
  bool _safeLandscapeInit = false;
  bool _safePortraitInit = false;

  EdgeInsets _pageSafeInsets(BuildContext context) {
    final mq = MediaQuery.of(context);
    final isLandscape = mq.orientation == Orientation.landscape;
    final p = MediaQuery.viewPaddingOf(context);
    var left = p.left;
    var right = p.right;
    if (isLandscape && left <= 0 && right <= 0) {
      // 横屏系统没报（沉浸式/刚旋转）时先按 32 兜底；
      // 之后即使系统晚一步上报，也只增不减，避免留白忽大忽小。
      left = 32;
      right = 32;
    }
    final now = EdgeInsets.fromLTRB(left, p.top, right, p.bottom);
    if (isLandscape) {
      if (!_safeLandscapeInit) {
        _safeLandscapeInit = true;
        _safeLandscape = now;
      } else {
        _safeLandscape = EdgeInsets.fromLTRB(
          now.left > _safeLandscape.left ? now.left : _safeLandscape.left,
          now.top > _safeLandscape.top ? now.top : _safeLandscape.top,
          now.right > _safeLandscape.right ? now.right : _safeLandscape.right,
          now.bottom > _safeLandscape.bottom
              ? now.bottom
              : _safeLandscape.bottom,
        );
      }
      return _safeLandscape;
    }
    if (!_safePortraitInit) {
      _safePortraitInit = true;
      _safePortrait = now;
    } else {
      _safePortrait = EdgeInsets.fromLTRB(
        now.left > _safePortrait.left ? now.left : _safePortrait.left,
        now.top > _safePortrait.top ? now.top : _safePortrait.top,
        now.right > _safePortrait.right ? now.right : _safePortrait.right,
        now.bottom > _safePortrait.bottom
            ? now.bottom
            : _safePortrait.bottom,
      );
    }
    return _safePortrait;
  }

  /// 页面自带的顶栏（创建/更新时间）。
  Widget? _pageTopBarWidget(BuildContext context, dynamic state) {
    final text = _chapterMetaText(state.chapterDetail);
    if (text == null) {
      return null;
    }
    return Builder(
      builder: (context) => IgnorePointer(
        child: Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 1),
          child: Text(
            text,
            textAlign: TextAlign.center,
            // 和底部信息栏使用同一个内层页面主题色；原来用外层 context
            // 取色，夜间模式下会留在暗色，和底栏不一致。
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurface.withValues(
                alpha: 0.6,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 页面自带的底栏（章节名 + 页码 + 时间）。
  Widget _pageBottomInfoBarWith(
    BuildContext context,
    dynamic state,
    int index,
    int total,
  ) {
    return _ReaderBottomInfoBar(
      chapterTitle: state.chapterDetail.title,
      // 内部显示时已 +1，这里传 0 基页号
      current: index,
      total: total,
      showPageNumbers: state.readerSettings.direction.isHorizontal,
    );
  }

  /// 悬浮按钮距底部的距离：底栏（含进度条/信息行）之上。
  double _actionsBottomOffset(
    BuildContext context,
    ReaderScreenLoadedState state,
  ) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final bars =
        bottomBarHeight +
        34 +
        (state.readerSettings.direction.isHorizontal ? 40 : 0);
    return bottomInset + bars + 14;
  }

  /// 上下模式是否真的能切到相邻章（没有相邻章或关闭自动翻章时不触发）。
  bool _canSwitchVertical(bool next) {
    if (!PreferencesRepository().autoNextChapter) {
      return false;
    }
    final state = _blocRef?.state;
    if (state is! ReaderScreenLoadedState) {
      return false;
    }
    final chapterId = state.chapterDetail.chapterId;
    final volumes = state.chapterDetail.volumes;
    return (next
            ? getNextChapter(volumes, chapterId)
            : getPreviousChapter(volumes, chapterId)) !=
        null;
  }

  /// 上下模式边界拉动/点击触发：用最近一次构建的 bloc context 切章。
  void _handleVerticalBoundary(bool next) {
    final ctx = _blocContext;
    final state = _blocRef?.state;
    if (ctx == null ||
        !ctx.mounted ||
        !mounted ||
        state is! ReaderScreenLoadedState) {
      _vPull.reset();
      return;
    }
    final chapterId = state.chapterDetail.chapterId;
    final volumes = state.chapterDetail.volumes;
    final accepted = _onBoundary(
      ctx,
      state,
      next,
      getPreviousChapter(volumes, chapterId)?.id,
      getNextChapter(volumes, chapterId)?.id,
    );
    if (!accepted) {
      _vPull.reset();
    }
  }

  /// 读到章节末尾/开头继续翻页时，按设置切到下一章/上一章。
  ///
  /// 返回是否真的发出了切章请求；调用方据此在失败时恢复拉动状态。
  bool _onBoundary(
    BuildContext context,
    ReaderScreenLoadedState state,
    bool next,
    int? prevChapterId,
    int? nextChapterId,
  ) {
    // 用最新偏好：从「更多→设置→阅读设置」改完开关后，阅读页 block 状态还是旧的，
    // 之前必须重启 App 才生效。
    if (!PreferencesRepository().autoNextChapter) {
      return false;
    }
    final now = DateTime.now();
    if (_lastBoundaryAt != null &&
        now.difference(_lastBoundaryAt!).inMilliseconds < 1000) {
      return false;
    }
    final targetId = next ? nextChapterId : prevChapterId;
    if (targetId == null) {
      final localizations = context.localizations();
      (next ? localizations.noNextChapter : localizations.noPreviousChapter)
          .toast();
      return false;
    }
    getIt<Logger>().i(
      'reader boundary: chapter=${state.chapterDetail.chapterId} -> '
      '$targetId next=$next flags=(begin=$next, end=${!next}) '
      'page=$_pageIndex/$_pageCount',
    );
    _lastBoundaryAt = now;
    _lastReadChapterIdForPopResult = targetId;
    // 往后翻从新章开头开始，往前翻直接落到上一章末尾。
    context.read<ReaderScreenBloc>().add(
          ReaderScreenChapterNavigated(
            chapterId: targetId,
            startAtBeginning: next,
            startAtEnd: !next,
          ),
        );
    return true;
  }

  /// 正文 widget 缓存：键盘 insets 每帧变化时父级会重建，
  /// 但正文没变就直接复用同一个 widget 实例，Flutter 会跳过整棵子树的构建。
  Widget? _contentWidgetCache;
  Object? _contentWidgetCacheKey;

  /// 上一次构建正文时的翻页动画：变了就一定要重建正文，
  /// 不能依赖缓存 key（曾出现设置了动画但正文没重建的情况）。
  ReaderPageTurn? _cachedPageTurn;

  Widget _contentFor(
    BuildContext context,
    ReaderScreenLoadedState state,
    int? prevChapterId,
    int? nextChapterId,
  ) {
    final key = Object.hash(
      state.chapterDetail.chapterId,
      // 字号也参与缓存 key：改了字号必须重新分页
      state.fontSize,
      state.readerSettings,
      state.chapterDetail.content,
      prevChapterId,
      nextChapterId,
      state.isHudVisible,
      _likeStates[state.chapterDetail.chapterId],
      _restoreToken,
      _searchHighlight,
      _searchHighlight == null ? null : _searchHighlightColor(context),
      _ttsHighlights,
      ReaderTtsService.instance.isActive,
    );
    if (_cachedPageTurn != state.readerSettings.pageTurn) {
      _cachedPageTurn = state.readerSettings.pageTurn;
      _contentWidgetCache = null;
      _contentWidgetCacheKey = null;
      if (showDebugTools) {
        getIt<Logger>().i(
          'page-turn: content rebuild ${state.readerSettings.pageTurn.name}',
        );
      }
    }
    final cached = _contentWidgetCache;
    if (cached != null && _contentWidgetCacheKey == key) {
      return cached;
    }
    final built = buildReaderContent(
      context,
      state,
      prevChapterId,
      nextChapterId,
      isHudVisible: state.isHudVisible,
    );
    _contentWidgetCache = built;
    _contentWidgetCacheKey = key;
    return built;
  }

  Widget buildReaderContent(
    BuildContext context,
    ReaderScreenLoadedState state,
    int? prevChapterId,
    int? nextChapterId, {
    required bool isHudVisible,
  }) {
    final bloc = context.read<ReaderScreenBloc>();
    final chapterDetail = state.chapterDetail;
    // 注音保持行内：只有真的放不下时才需要换行，目前不做强制换行。
    final readerContent = _preparedContent(
      chapterDetail,
      settings: state.readerSettings,
    );
    final paymentInfo = chapterDetail.paymentInfo;
    final loadingStatus = state.loadingStatus;
    final fontSize = state.fontSize;
    final chapterId = chapterDetail.chapterId;
    final ttsTapActive = (ReaderTtsService.instance.isActive ||
            ReaderTtsService.instance.isRecoverable) &&
        ReaderTtsService.instance.isCurrentChapter(
          novelId: widget.novelId,
          chapterId: chapterId,
        );
    final initialTtsPage = _pendingInitialTtsPage;
    if (initialTtsPage != null &&
        ttsTapActive &&
        state.readerSettings.direction.isHorizontal) {
      _pendingInitialTtsPage = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _horizontalKeys[chapterId]
            ?.currentState
            ?.revealPage(initialTtsPage);
      });
    }
    if (ttsTapActive && _ttsHighlightChapterId != chapterId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncTtsHighlight();
      });
    }
    if (widget.resumeTts &&
        !_resumeTtsAttempted &&
        chapterId == widget.chapterId) {
      _resumeTtsAttempted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_resumeTtsFromEntry(context, state));
      });
    }
    final pendingTtsChapter = _pendingTtsChapter;
    if (pendingTtsChapter != null && pendingTtsChapter != chapterId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _pendingTtsChapter != pendingTtsChapter) return;
        final current = _blocRef?.state;
        if (current is ReaderScreenLoadedState &&
            current.chapterDetail.chapterId != pendingTtsChapter) {
          _pendingTtsChapter = null;
          _blocRef?.add(
            ReaderScreenChapterNavigated(
              chapterId: pendingTtsChapter,
              startAtBeginning: true,
            ),
          );
        }
      });
    } else if (pendingTtsChapter == chapterId) {
      _pendingTtsChapter = null;
    }
    if (_searchHighlight != null &&
        (_searchHighlight!.chapterId != chapterId ||
            _searchHighlight!.firstLineIndent !=
                state.readerSettings.firstLineIndent)) {
      _searchHighlight = null;
    }
    final searchHighlights = _searchHighlight?.ranges;
    final searchHighlightColor =
        searchHighlights == null ? null : _searchHighlightColor(context);
    final ttsHighlightColor = _ttsHighlights == null
        ? null
        : Theme.of(context).colorScheme.primary.withValues(alpha: 0.30);
    // 内容换了（章节或阅读方向）就丢弃旧的选区状态：旧的 SelectionArea/
    // TapAwareSelection 持有选区时会把 AbsorbPointer 保持为 true，
    // 或者把手势识别器绑定在旧内容上，切到上下模式就滑不动了。
    final selectionContext = '$chapterId-${state.readerSettings.direction.name}';
    if (_selectionContext != selectionContext) {
      final hadSelection = _hasTextSelection;
      _selectionContext = selectionContext;
      _selectionKey = GlobalKey<TapAwareSelectionState>();
      _hasTextSelection = false;
      if (showDebugTools) {
        getIt<Logger>().i(
          'reader-diag: selection state reset context=$selectionContext '
          'hadSelection=$hadSelection',
        );
      }
    }

    // 进入新章节时丢弃旧位置，使用章节加载时的初始位置。
    if (_lastPositionChapterId != chapterId) {
      final elements = chapterDetail.content.elements;
      final blankCount = elements.where(isBlankTextElement).length;
      getIt<Logger>().i(
        'reader-diag: chapter change old=${_lastPositionChapterId ?? '-'} '
        'new=$chapterId, elements=${elements.length} '
        'blankText=$blankCount, reset lastPosition (was $_lastPosition)',
      );
      _lastPositionChapterId = chapterId;
      _lastPosition = null;
      if (widget.resumeTts &&
          !_resumeTtsAttempted &&
          widget.initialTtsPosition != null &&
          chapterId == widget.chapterId) {
        _lastPosition = widget.initialTtsPosition;
      }
      _modePositions.clear();
      _vPull.reset(notify: false);
      if (_ttsHighlightChapterId != chapterId) {
        _ttsHighlightChapterId = chapterId;
        _ttsHighlights = null;
        _lastTtsHighlightKey = null;
        _lastTtsFollowKey = null;
      }
    }
    var position = _lastPosition ?? state.position;
    var centerOnPosition = false;
    final directionName = state.readerSettings.direction.name;
    final previousDirection = _lastDirectionName;
    if (previousDirection != null && previousDirection != directionName) {
      _vPull.reset(notify: false);
      _restoreToken++;
      // 同一位置来回切模式时，直接回到「上次离开该模式时」的位置，
      // 不要用另一个模式的中间位置再算一遍（会越切越偏）。
      // 没有真正移动过（位置只差一两个元素）时保留上次记下的位置，
      // 避免来回切模式被「重排后的微小偏移」累积带偏。
      // 用当前模式自己报出的位置当锚点：
      // 上下模式 = 视口顶部那一行；左右模式 = 当前页页首。
      final basePosition = _lastPosition ?? state.position;
      final liveByMode = previousDirection == 'vertical'
          ? _scrollKeys[chapterId]?.currentState?.topVisiblePosition()
          : _horizontalKeys[chapterId]?.currentState?.currentPagePosition();
      final live = liveByMode ?? basePosition;
      final entered = _modeEnterPosition;
      final moved = entered == null ||
          (entered.elementIndex - live.elementIndex).abs() > 1;
      _modePositions[previousDirection] = live;
      if (moved) {
        // 在刚才那个模式里移动过：目标模式之前记的位置已经过期。
        _modePositions.remove(directionName);
      }
      final saved = _modePositions[directionName];
      // 没有该模式的旧位置时用刚算出的 live（当前屏幕上真正看到的位置），
      // 而不是 _lastPosition（可能是另一个模式遗留的旧值）。
      position = saved ?? live;
      _modeEnterPosition = position;
      // 上下 → 左右：把当前（视口中间的）位置做锚点居中排版，
      // 保证屏幕上正在读的那句话落在页面中间。
      // 如果是回到上次离开左右时的位置（saved），它本来就是页首，不用再居中。
      centerOnPosition = previousDirection == 'vertical' && saved == null;
      getIt<Logger>().i(
        'reader-diag: direction changed '
        '$previousDirection -> $directionName, restoreToken=$_restoreToken '
        'center=$centerOnPosition saved=${_modePositions[directionName] != null} '
        'moved=$moved live=(e${live.elementIndex},'
        'c${live.elementCharacterIndex},t${live.elementTopOffset.toStringAsFixed(1)}) '
        'use=(e${position.elementIndex},c${position.elementCharacterIndex},'
        't${position.elementTopOffset.toStringAsFixed(1)})',
      );
    }
    _lastDirectionName = directionName;
    if (showDebugTools) {
      getIt<Logger>().i(
        'reader-diag: build content chapter=$chapterId '
        'dir=${state.readerSettings.direction.name} '
        'statePos=(e${state.position.elementIndex},c${state.position.elementCharacterIndex},'
        't${state.position.elementTopOffset.toStringAsFixed(1)}) '
        'lastPos=(e${_lastPosition?.elementIndex},c${_lastPosition?.elementCharacterIndex},'
        't${_lastPosition?.elementTopOffset.toStringAsFixed(1)}) '
        'use=(e${position.elementIndex},c${position.elementCharacterIndex},'
        't${position.elementTopOffset.toStringAsFixed(1)})',
      );
    }

    // 鸿蒙上出现过「请求成功但整页空白」的情况：内容元素为空时给出明确提示，
    // 而不是留一块白屏让人无法判断。
    final hasContent = readerContent.elements.isNotEmpty;
    if (loadingStatus.isLoading() && !hasContent) {
      return const Center(
        child: SizedBox(
          width: 40,
          height: 40,
          child: AppLoadingIndicator(),
        ),
      );
    }

    final paymentDetail =
        paymentInfo != null ? PaymentDetail(paymentInfo: paymentInfo) : null;

    final Widget? endComments =
        state.readerSettings.showEndComments && paymentDetail == null
            ? ChapterEndComments(
                key: ValueKey('end-comments-$chapterId'),
                bloc: _endCommentsBloc(chapterId),
                chapterId: chapterId,
                scrollable: state.readerSettings.direction.isHorizontal,
                onTap: () => _toggleHud(context),
                onClose: () => _closeEndComments(bloc),
              )
            : null;

    final scrollReader = ChapterContentScroll(
      tail: endComments,
      key: _scrollKeyFor(chapterId),
      onProgressChanged: (progress) {
        final suppress = _suppressVerticalProgress;
        if (suppress != null &&
            DateTime.now().isBefore(suppress)) {
          return;
        }
        if (mounted && (_verticalProgress.value - progress).abs() > 0.001) {
          _verticalProgress.value = progress;
        }
        if (_historyChapterId == chapterId) {
          _historyProgress = progress;
          _scheduleHistoryWrite(state);
        }
      },
      fontSize: fontSize,
      lineHeight: state.readerSettings.lineHeight,
      content: readerContent,
      padding: EdgeInsets.symmetric(
        horizontal: state.readerSettings.horizontalMargin +
            (isDesktop ? 100 : 0),
        vertical: state.readerSettings.verticalMargin + kToolbarHeight + 20,
      ),
      position: position,
      restoreToken: _restoreToken,
      showOriginalBlank: state.readerSettings.showOriginalBlank,
      searchHighlights: searchHighlights,
      searchHighlightColor: searchHighlightColor,
      ttsHighlights: _ttsHighlights,
      ttsHighlightColor: ttsHighlightColor,
      onTtsTapPosition: ttsTapActive ? _onTtsTextTap : null,
      onUserScroll: _onTtsManualBrowse,
      physics: _vPullPhysics,
      onStepBoundary: (next) => _vPull.startTap(
        next,
        canSwitch: _canSwitchVertical(next),
        animate: !reduceMotionOf(context),
      ),
      onPositionChange: (value) {
        _lastPosition = value;
        bloc.add(ReaderScreenPositionChanged(position: value));
      },
    );

    if (!hasContent) {
      final localizations = context.localizations();
      final detail = state.chapterDetail;
      final String message;
      if (detail.levelLimited) {
        final level = detail.requiredLevel;
        message = level != null && level > 0
            ? localizations.readerLevelRequired(level)
            : localizations.readerLevelRequiredUnknown;
      } else {
        message = localizations.errorParse;
      }
      return _buildReaderMessage(context, message: message);
    }

    final direction = state.readerSettings.direction;
    final Widget content;
    if (paymentDetail != null) {
      content = paymentDetail;
    } else if (direction.isHorizontal) {
      content = ChapterContentHorizontal(
        tailPage: endComments,
        key: _keyForChapter(chapterId),
        openAtEnd: state.openAtEnd,
        restoreToken: _restoreToken,
        showOriginalBlank: state.readerSettings.showOriginalBlank,
        searchHighlights: searchHighlights,
        searchHighlightColor: searchHighlightColor,
        ttsHighlights: _ttsHighlights,
        ttsHighlightColor: ttsHighlightColor,
        onTtsTapPosition: ttsTapActive ? _onTtsTextTap : null,
        onUserBrowse: _onTtsManualBrowse,
        searchHighlightActive: _searchHighlight != null,
        onSearchHighlightTap: _clearSearchHighlight,
        pageTurn: state.readerSettings.pageTurn,
          // 顶栏/底栏属于页面本身，翻页时随页面移动
        pageTopBar: _pageTopBarWidget(context, state),
        pageBottomBarBuilder: (index, total) =>
            _pageBottomInfoBarWith(context, state, index, total),
        pageSafeInsets: _pageSafeInsets(context),
        centerOnPosition: centerOnPosition,
        fontSize: fontSize,
        lineHeight: state.readerSettings.lineHeight,
        content: readerContent,
        direction: direction,
        verticalWriting: state.readerSettings.isVerticalWriting,
        padding: EdgeInsets.symmetric(
          horizontal: state.readerSettings.horizontalMargin,
          vertical: state.readerSettings.verticalMargin,
        ),
        position: position,
        onPositionChange: (value) {
          _lastPosition = value;
          bloc.add(ReaderScreenPositionChanged(position: value));
        },
        onPageSettled: (current, total) {
          _einkFlash.onPageSettled(
            chapterId: chapterId,
            pageIndex: current,
            enabled: PreferencesRepository().reduceMotion &&
                PreferencesRepository().einkPageFlash,
          );
        },
        onPageChanged: (current, total) {
          if (_pageIndex != current || _pageCount != total) {
            setState(() {
              _pageIndex = current;
              _pageCount = total;
            });
          }
          if (_historyChapterId == chapterId) {
            _historyPage = current + 1;
            _historyPageCount = total;
            _historyProgress = total > 0 ? (current + 1) / total : 0;
            _scheduleHistoryWrite(state);
          }
        },
        // 中间区域永远切换顶/底栏；左右两侧由翻页组件自己处理
        onCenterTap: () => _toggleHud(context),
        onImageLongPress: (url) => context.push(
          RoutePath.imageViewer,
          extra: {'url': url},
        ),
        canSwitchChapter: (next) {
          if (!PreferencesRepository().autoNextChapter) {
            return false;
          }
          return (next ? nextChapterId : prevChapterId) != null;
        },
        onBoundary: (next) => _onBoundary(
          context,
          state,
          next,
          prevChapterId,
          nextChapterId,
        ),
      );
    } else {
      content = NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollStartNotification &&
              notification.dragDetails != null &&
              showDebugTools) {
            getIt<Logger>().i('reader-gesture: vertical drag start');
          }
          if (notification is ScrollEndNotification) {
            _vPull.endDrag(canSwitch: _canSwitchVertical(_vPull.next));
          }
          return false;
        },
        child: AnimatedBuilder(
          animation: _vPull,
          child: scrollReader,
          builder: (context, child) {
            final pull = _vPull;
            final travel = pull.travel;
            final translateY = pull.next ? -travel : travel;
            return Stack(
              fit: StackFit.expand,
              children: [
                Transform.translate(
                  offset: Offset(0, translateY),
                  child: child,
                ),
                if (pull.visible && travel > 0.5)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: pull.next ? null : 0,
                    bottom: pull.next ? 0 : null,
                    height: travel,
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: ChapterBoundaryHint(
                          horizontal: false,
                          next: pull.next,
                          rtl: false,
                          phase: pull.phase,
                          ready: pull.ready,
                          canSwitch: _canSwitchVertical(pull.next),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      );
    }

    Widget contentWidget = content;
    if (state.readerSettings.allowTextSelection &&
        paymentDetail == null) {
      // 长按选择文字复制；点非选中区域时先取消选中，再把点击交给 HUD 切换
      // 左右翻页模式下，点击由 ChapterContentHorizontal 自己按「左/中/右」分区处理：
      // 左右是翻页，中间才是呼出顶栏底栏。这里如果再调用 _toggleHud，
      // 翻页点击会顺带把顶栏底栏呼出来。
      contentWidget = TapAwareSelection(
        verticalWriting: state.readerSettings.direction.isHorizontal &&
            state.readerSettings.isVerticalWriting,
        mirroredColumns: !direction.isRightToLeft,
        key: _selectionKey,
        // 直排把英文和数字换成了全角，复制时还原。
        textFilter: state.readerSettings.isVerticalWriting
            ? restoreHalfWidth
            : null,
        onTap: state.readerSettings.direction.isHorizontal
            ? () {}
            : () {
                void toggle() {
                  if (!mounted) return;
                  final at = _lastTtsTextTapAt;
                  if (at != null &&
                      DateTime.now().difference(at) <
                          const Duration(milliseconds: 500)) {
                    return;
                  }
                  if (_searchHighlight != null) {
                    _clearSearchHighlight();
                    return;
                  }
                  if (showDebugTools) {
                    getIt<Logger>().i(
                      'reader-gesture: hud tap dir=vertical via selection',
                    );
                  }
                  _toggleHud(context);
                }

                if (ReaderTtsService.instance.isActive) {
                  Future<void>.delayed(
                    const Duration(milliseconds: 80),
                    toggle,
                  );
                  return;
                }
                toggle();
              },
        onSelectionChanged: (has) {
          if (showDebugTools) {
            getIt<Logger>().i('reader-gesture: selection=$has');
          }
          if (has) {
            _clearSearchHighlight();
          }
          if (has != _hasTextSelection) {
            setState(() => _hasTextSelection = has);
          }
        },
        onSelectionTap: (position) {
          if (state.readerSettings.direction.isHorizontal) {
            _keyForChapter(chapterId).currentState?.tapAfterDismiss(position);
          }
        },
        onSearchSelection: (text) =>
            _openChapterSearch(context, state, query: text),
        onWebSearch: _webSearch,
        child: contentWidget,
      );
    }

    // 当前章节的 key 在进度条回调里按 chapterId 取用。
    // 开启文字选中后，点击由 TapAwareSelection 统一处理，
    // 避免外层再叠一层导致一次点击被切换两次（表现为“点了没反应”）。
    final selectionMode = state.readerSettings.allowTextSelection &&
        paymentDetail == null;
    final body = selectionMode
        ? contentWidget
        : isDesktop
            ? Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (event) {
                  if (ChapterEndComments.ownsPointer(event.pointer) ||
                      LinkedRubyText.ownsPointer(event.pointer)) {
                    return;
                  }
                  if (_searchHighlight != null) {
                    _clearSearchHighlight();
                    return;
                  }
                  _toggleHud(context);
                },
                child: contentWidget,
              )
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (_searchHighlight != null) {
                    _clearSearchHighlight();
                    return;
                  }
                  if (showDebugTools) {
                    getIt<Logger>().i(
                      'reader-gesture: hud tap dir='
                      '${state.readerSettings.direction.name}',
                    );
                  }
                  _toggleHud(context);
                },
                child: contentWidget,
              );

    // 只有真正影响阅读的输入变化时才重建正文，否则复用上次的 widget，
    // 避免安卓键盘动画期间每帧重建（收起键盘卡顿的主因）。
    final bodyKey = Object.hashAll(<Object?>[
      readerBodyStateKey(state),
      paymentDetail,
      _selectionKey,
      _restoreToken,
      _searchHighlight,
      _searchHighlight == null ? null : _searchHighlightColor(context),
      _ttsHighlights,
      ttsTapActive,
      // 纸张设置变化要让正文树重建（否则改模糊/灰度/图片要等翻页才生效）
      _paper.mode,
      _paper.builtin,
      _paper.imagePath,
      _paper.fit,
      _paper.dark,
      _paper.color,
      _paper.letterboxColor,
      _paper.blurSigma,
      _paper.grayscale,
    ]);
    if (_bodyCacheKey != bodyKey || _bodyCache == null) {
      _bodyCacheKey = bodyKey;
      _bodyCache = body;
    }

    return Stack(
      children: [
        Positioned.fill(child: _bodyCache!),
        if (state.readerSettings.showChapterActions && paymentDetail == null)
          ValueListenableBuilder<int>(
            valueListenable: readerPaperRevision,
            builder: (context, _, __) {
              final livePaper = ReaderPaper.load();
              return ChapterActionsButton(
                visible: isHudVisible,
                likeCount: _likeStates[chapterDetail.chapterId]?.count ??
                    chapterDetail.likeCount,
                liked: _isLiked(chapterDetail),
                onLike: () => _toggleLike(context, chapterDetail),
                onShare: () => _shareChapter(context, chapterDetail),
                // 解析不到收款人，说明这一章没有打赏入口。
                onReward: chapterDetail.rewardUserId == null
                    ? null
                    : () => _rewardChapter(context, chapterDetail),
                barColor: livePaper.hasBackground
                    ? livePaper.barColor(context)
                    : Theme.of(context).colorScheme.surface,
                foregroundColor: livePaper.hasBackground
                    ? livePaper.barForeground(context)
                    : Theme.of(context).colorScheme.onSurface,
                itemColor: _actionsItemColorFor(context, livePaper),
                itemForegroundColor: _actionsItemForegroundColorFor(
                  context,
                  livePaper,
                ),
                bottomOffset: _actionsBottomOffset(context, state),
                // 上下模式右侧有进度条：按钮改成向左展开，互不遮挡。
                expandAxis: state.readerSettings.direction.isHorizontal
                    ? Axis.vertical
                    : Axis.horizontal,
              );
            },
          ),
      ],
    );
  }

  void _onTtsTextTap(int elementIndex, int characterOffset) {
    final state = _blocRef?.state;
    if (state is! ReaderScreenLoadedState) return;
    final service = ReaderTtsService.instance;
    if ((!service.isActive && !service.isRecoverable) ||
        !service.isCurrentChapter(
          novelId: widget.novelId,
          chapterId: state.chapterDetail.chapterId,
        )) {
      return;
    }
    final position = ReadPosition(
      elementIndex: elementIndex,
      elementTopOffset: 0,
      elementCharacterIndex: characterOffset,
      articleCharacterIndex: characterOffset,
    );
    _lastTtsTextTapAt = DateTime.now();
    _ttsFollowPaused = false;
    _lastTtsFollowKey = null;
    _lastTtsHighlightKey = null;
    unawaited(service.jumpToPosition(position));
  }

  ReadPosition? _resumeTargetPosition(ReaderScreenLoadedState state) {
    final explicit = widget.initialTtsPosition;
    if (explicit != null) return explicit;
    final page = widget.initialTtsPageIndex;
    if (page == null) return null;
    final boundaries = _horizontalKeys[widget.chapterId]
        ?.currentState
        ?.ttsPageBoundaries();
    if (boundaries == null) return null;
    for (final boundary in boundaries) {
      if (boundary.pageIndex == page) {
        return ReadPosition(
          elementIndex: boundary.elementIndex,
          elementTopOffset: 0,
          elementCharacterIndex: boundary.characterIndex,
          articleCharacterIndex: boundary.characterIndex,
        );
      }
    }
    return null;
  }

  Future<void> _resumeTtsFromEntry(
    BuildContext context,
    ReaderScreenLoadedState state,
  ) async {
    final service = ReaderTtsService.instance;
    final target = _resumeTargetPosition(state);
    if (target != null) _lastPosition = target;
    getIt<Logger>().i(
      'tts resume entry active=${service.isActive} '
      'paused=${service.isPaused} '
      'current=${service.isCurrentChapter(novelId: widget.novelId, chapterId: widget.chapterId)} '
      'target=${target?.elementIndex}/${target?.elementCharacterIndex}',
    );
    final sameChapter = service.isCurrentChapter(
      novelId: widget.novelId,
      chapterId: widget.chapterId,
    );
    if (sameChapter && service.isActive) {
      if (target != null) {
        await service.jumpToPosition(target);
      } else if (service.isPaused) {
        await service.resume();
      }
      return;
    }
    if (sameChapter && service.isRecoverable) {
      await service.jumpToPosition(
        target ?? widget.initialTtsPosition ?? _lastPosition ?? state.position,
      );
      return;
    }
    if (service.isActive) {
      await service.stop();
    }
    if (!context.mounted) return;
    await _toggleTts(
      context,
      state,
      respectPreviousBookmark: target == null,
    );
  }

  Future<void> _toggleTts(
    BuildContext context,
    ReaderScreenLoadedState state, {
    bool respectPreviousBookmark = false,
  }) async {
    final service = ReaderTtsService.instance;
    if (!service.isSupported) return;
    if (service.isActive) {
      await service.stop();
      return;
    }
    final ttsSource = (await const TtsSettingsStore().load()).source;
    if (!context.mounted) return;
    final missing = [
      if (SystemLibraries.isMissing(SystemLibrary.mpv)) SystemLibrary.mpv,
      if (ttsSource == 'system' &&
          SystemLibraries.isMissing(SystemLibrary.espeak))
        SystemLibrary.espeak,
    ];
    if (missing.isNotEmpty) {
      await showSystemLibraryDialog(
        context,
        missing: missing,
        installCommand: SystemLibraries.installCommand(missing),
      );
      return;
    }
    final detail = state.chapterDetail;
    if (detail.levelLimited || detail.paymentInfo != null) {
      '当前章节暂不可朗读'.toast();
      return;
    }
    final preparedContent = _preparedContent(
      detail,
      settings: state.readerSettings,
    );
    final pageBoundaries = state.readerSettings.direction.isHorizontal
        ? _horizontalKeys[detail.chapterId]
                ?.currentState
                ?.ttsPageBoundaries() ??
            const <TtsPageBoundary>[]
        : const <TtsPageBoundary>[];
    if (ttsSegmentsForContent(preparedContent).isEmpty) {
      '当前章节没有可朗读内容'.toast();
      return;
    }
    try {
      final userId = await _historyUserIdValue();
      await service.startChapter(
        chapterDetail: detail,
        position: _lastPosition ?? state.position,
        userId: userId,
        bookTitle: widget.novelTitle ?? detail.title,
        novelId: widget.novelId,
        content: preparedContent,
        pageBoundaries: pageBoundaries,
        firstLineIndent: state.readerSettings.firstLineIndent,
        alignToPageStart: state.readerSettings.direction.isHorizontal,
        respectPreviousBookmark: respectPreviousBookmark,
        coverUrl: widget.coverUrl,
      );
    } catch (error) {
      error.toString().toast();
    }
  }

  /// 文内搜索：在当前渲染正文里找关键词，点结果跳到对应位置并高亮。
  ///
  /// 搜索基于 _preparedContent（含首行缩进），避免字符下标和实际排版错位。
  Future<void> _openChapterSearch(
    BuildContext context,
    ReaderScreenLoadedState state, {
    String? query,
  }) async {
    final content = _preparedContent(
      state.chapterDetail,
      settings: state.readerSettings,
    );
    // 选中文字后打开搜索时，先结束当前选区。否则关闭搜索面板后正文仍在
    // AbsorbPointer 后面，看起来像页面无法触摸。
    _selectionKey.currentState?.clearSelection();
    final result = await showModalBottomSheet<_ChapterSearchSheetResult>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => _ChapterSearchSheet(
        content: content,
        initialQuery: query,
      ),
    );
    if (result == null || !context.mounted) {
      return;
    }
    final hits = findChapterSearchHits(content, result.keyword);
    final ranges = <int, List<TextSearchRange>>{};
    for (final hit in hits) {
      ranges
          .putIfAbsent(hit.elementIndex, () => <TextSearchRange>[])
          .add(TextSearchRange(start: hit.start, end: hit.end));
    }
    final highlight = _ChapterSearchHighlight(
      chapterId: state.chapterDetail.chapterId,
      firstLineIndent: state.readerSettings.firstLineIndent,
      ranges: ranges,
    );
    _selectionKey.currentState?.clearSelection();
    _jumpToReadPosition(
      context,
      ReadPosition(
        elementIndex: result.hit.elementIndex,
        elementTopOffset: 0,
        elementCharacterIndex: result.hit.start,
        articleCharacterIndex: result.hit.start,
      ),
      highlight: highlight,
    );
  }

  /// 跳到指定位置（重新对齐当前阅读模式）。
  void _jumpToReadPosition(
    BuildContext context,
    ReadPosition position, {
    _ChapterSearchHighlight? highlight,
  }) {
    final bloc = context.read<ReaderScreenBloc>();
    setState(() {
      _lastPosition = position;
      _restoreToken++;
      _searchHighlight = highlight;
      // 正文有 _contentFor 和 bodyKey 两层缓存；跳转必须让两层都失效，
      // 否则位置虽然写进了阅读进度，画面却仍旧停在原处。
      _contentWidgetCache = null;
      _contentWidgetCacheKey = null;
      _bodyCache = null;
      _bodyCacheKey = null;
    });
    bloc.add(ReaderScreenPositionChanged(position: position));
  }

  /// 用系统浏览器搜索选中的文字。
  Future<void> _webSearch(String text) async {
    final uri = Uri.https('www.bing.com', '/search', {'q': text});
    if (isOhos) {
      // 鸿蒙没有 url_launcher 实现：走原生通道用系统浏览器打开
      try {
        await _filesChannel.invokeMethod<bool>(
          'openUrl',
          {'url': uri.toString()},
        );
        return;
      } catch (_) {
        // 落到下面的通用实现
      }
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// 标题与正文之间的「创建 / 更新」时间，两者必须在一行里显示。
  String? _chapterMetaText(ChapterDetail detail) {
    final created = detail.createdAt;
    final updated = detail.updatedAt;
    if (created == null && updated == null) {
      return null;
    }
    final parts = <String>[];
    if (created != null) {
      parts.add('创建 $created');
    }
    if (updated != null) {
      parts.add('更新 $updated');
    }
    return parts.join('   ');
  }

  bool _isLiked(ChapterDetail detail) =>
      _likeStates[detail.chapterId]?.liked ??
      (detail.liked ||
          PreferencesRepository().isChapterLiked(detail.chapterId));

  /// 点赞 / 取消点赞。
  ///
  /// 站点章节页不反映「是否已点赞」（页面始终是 do-thumbs-up2），
  /// 所以状态本地记录；数字直接用接口返回的 `num`（站点实时值）。
  Future<void> _toggleLike(BuildContext context, ChapterDetail detail) async {
    final chapterId = detail.chapterId;
    final repository = getIt<MasiroRepository>();
    final prefs = PreferencesRepository();
    final l = context.localizations();
    final known = _likeStates[chapterId];
    final wasLiked = _isLiked(detail);
    final baseCount = known?.count ?? detail.likeCount;

    final result = await repository.setChapterThumbUp(
      chapterId,
      up: !wasLiked,
      csrfToken: detail.csrfToken,
    );
    if (!context.mounted) {
      return;
    }

    if (!result.ok && !result.alreadyDone) {
      // 真的失败（网络/登录）：本地状态保持不变
      (result.msg ?? '点赞失败，请检查登录状态或网络').toast();
      return;
    }
    if (result.alreadyDone) {
      // 站点认为「已经是目标状态」：说明之前就点过（老版本留下的记录），
      // 直接把状态对齐，不再报错——第一次点击也算成功。
      await prefs.setChapterLiked(chapterId, !wasLiked);
      if (!context.mounted) {
        return;
      }
      setState(() {
        _likeStates[chapterId] = (
          count: result.num ?? baseCount,
          liked: !wasLiked,
        );
      });
      (wasLiked ? l.readerUnliked : l.readerLiked).toast();
      return;
    }

    await prefs.setChapterLiked(chapterId, !wasLiked);
    if (!context.mounted) {
      return;
    }
    setState(() {
      _likeStates[chapterId] = (
        count: result.num ?? baseCount,
        liked: !wasLiked,
      );
    });
    (wasLiked ? l.readerUnliked : l.readerLiked).toast();
  }

  /// 打赏：弹出与网页一致的税率表 + 金额输入，成功后提示站点返回的消息。
  Future<void> _rewardChapter(
    BuildContext context,
    ChapterDetail detail,
  ) async {
    final payUser = detail.rewardUserId;
    if (payUser == null) {
      return;
    }
    // 用根 navigator 的 context：避免弹窗继承阅读页的纸张主题
    // （否则输入框会变成纸张底色，看不清）
    final dialogContext =
        Navigator.of(context, rootNavigator: true).overlay?.context ?? context;
    final cost = await showDialog<int>(
      context: dialogContext,
      builder: (_) => const RewardDialog(),
    );
    if (cost == null || !context.mounted) {
      return;
    }
    final result = await getIt<MasiroRepository>().rewardChapter(
      payUser: payUser,
      cost: cost,
      csrfToken: detail.csrfToken,
      chapterId: detail.chapterId,
    );
    if (!context.mounted) {
      return;
    }
    if (result.ok) {
      (result.msg ?? '打赏成功！').toast();
    } else {
      (result.msg ?? context.localizations().rewardFailed).toast();
    }
  }

  /// 分享章节：手机走系统分享面板，桌面复制链接并轻提示。
  Future<void> _shareChapter(
    BuildContext context,
    ChapterDetail detail,
  ) async {
    final link = chapterShareLink(detail.chapterId);
    final text = '${detail.title} $link';

    // 鸿蒙：走原生分享通道（和日志分享同一个方法）。
    if (isOhos) {
      try {
        final shared = await _filesChannel.invokeMethod<bool>(
          'shareText',
          {'text': text},
        );
        if (shared ?? false) {
          return;
        }
      } catch (_) {
        // 分享不可用时回落到复制。
      }
    } else if (await trySystemShare(text)) {
      // 安卓 / iOS：系统分享面板
      return;
    }

    await Clipboard.setData(ClipboardData(text: link));
    if (!context.mounted) {
      return;
    }
    '已复制链接：$link'.toast();
  }

  /// 底栏章节名点击后，列出本书全部章节供跳转。
  Future<void> _showChapterList(
    BuildContext context,
    ReaderScreenLoadedState state,
  ) async {
    // 先取 bloc：Sheet 的 builder context 在 Provider 之上，取不到 ReaderScreenBloc。
    final bloc = context.read<ReaderScreenBloc>();
    final currentId = state.chapterDetail.chapterId;
    final chapterId = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.6,
          child: ChapterListSheet(
            volumes: state.chapterDetail.volumes,
            currentChapterId: currentId,
            // 和详情页的章节列表共用同一个设置。
            initialReversed: PreferencesRepository()
                .novelChapterOrderReversed(widget.novelId),
            onOrderChanged: (reversed) => unawaited(
              PreferencesRepository()
                  .setNovelChapterOrderReversed(widget.novelId, reversed),
            ),
          ),
        ),
      ),
    );
    if (chapterId == null || chapterId == currentId || bloc.isClosed) {
      return;
    }
    _lastReadChapterIdForPopResult = chapterId;
    bloc.add(
      ReaderScreenChapterNavigated(
        chapterId: chapterId,
        startAtBeginning: true,
      ),
    );
  }

  void _toggleHud(BuildContext context) {
    context.read<ReaderScreenBloc>().add(ReaderScreenHudToggled());
  }

  bool _confirmingExit = false;

  /// 系统返回键：正在阅读时先确认再退出；加载中和错误页直接退出。
  /// 顶栏的返回按钮不经过这里，直接退出。
  Future<void> _confirmExit(BuildContext context) async {
    if (_confirmingExit) {
      return;
    }
    if (_blocRef?.state is ReaderScreenLoadedState) {
      _confirmingExit = true;
      final l = context.localizations();
      // 用根导航的 context，弹窗不带阅读页的纸张主题。
      final confirmed = await showDialog<bool>(
        context: Navigator.of(context, rootNavigator: true).overlay?.context ??
            context,
        builder: (dialogContext) => AlertDialog(
          title: Text(l.readerExitTitle),
          content: Text(l.readerExitMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l.cancel),
            ),
            FilledButton(
              autofocus: true,
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l.exit),
            ),
          ],
        ),
      );
      _confirmingExit = false;
      if (confirmed != true || !context.mounted) {
        return;
      }
    }
    await _backToPrevScreen(context);
  }

  /// 打开小说详情。从详情页进来的就退回去，否则用详情页替换阅读页，
  /// 避免两个页面反复叠加。
  Future<void> _openNovelDetail(BuildContext context) async {
    if (widget.openedFromNovel) {
      await _backToPrevScreen(context);
      return;
    }
    if (_historyExiting) {
      return;
    }
    _historyExiting = true;
    _historyTimer?.cancel();
    await _writeReadingHistory();
    _historySignature = '';
    if (context.mounted) {
      context.pushReplacement(
        RoutePath.novel,
        extra: {'novelId': widget.novelId},
      );
    }
  }

  Future<void> _backToPrevScreen(BuildContext context) async {
    if (_historyExiting) {
      return;
    }
    _historyExiting = true;
    _historyTimer?.cancel();
    await _writeReadingHistory();
    _historySignature = '';
    if (!context.mounted) {
      return;
    }
    context.pop(_lastReadChapterIdForPopResult);
  }
}



/// 阅读区底部信息：左侧章节名，右侧页码与系统时间（顶栏底栏收起时显示）。
class _BottomInfoRow extends StatelessWidget {
  final String chapterTitle;
  final int current;
  final int total;
  final bool showPageNumbers;

  const _BottomInfoRow({
    required this.chapterTitle,
    required this.current,
    required this.total,
    required this.showPageNumbers,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
    );
    return IgnorePointer(
      child: Row(
        children: [
          Expanded(
            child: Text(
              chapterTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          const SizedBox(width: 12),
          StreamBuilder<DateTime>(
            stream: Stream<DateTime>.periodic(
              const Duration(seconds: 30),
              (_) => DateTime.now(),
            ),
            initialData: DateTime.now(),
            builder: (context, snapshot) {
              final now = snapshot.data ?? DateTime.now();
              final clock = '${now.hour.toString().padLeft(2, '0')}:'
                  '${now.minute.toString().padLeft(2, '0')}';
              final pages =
                  showPageNumbers && total > 0 ? '${current + 1}/$total  ' : '';
              return Text('$pages$clock', style: style);
            },
          ),
        ],
      ),
    );
  }
}


/// 上下滚动模式的竖向进度条：带刻度、可拖动。
class _VerticalScrubber extends StatelessWidget {
  final bool visible;
  final double progress;
  final ValueChanged<double> onSeek;
  final ValueChanged<double> onSeekEnd;

  /// 背景色跟随顶栏/底栏（纸张模式下与纸张一致）。
  final Color? backgroundColor;
  final Color? foregroundColor;

  const _VerticalScrubber({
    required this.visible,
    required this.progress,
    required this.onSeek,
    required this.onSeekEnd,
    this.backgroundColor,
    this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 40,
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: backgroundColor ?? theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
      child: KeyboardControl(
        axis: Axis.vertical,
        onAdjust: (forward) {
          if (forward ? progress >= 1 : progress <= 0) {
            return false;
          }
          onSeekEnd((progress + (forward ? 0.05 : -0.05)).clamp(0.0, 1.0));
          return true;
        },
        child: RotatedBox(
          // 旋转 90°：进度 0 在顶部，随阅读向下增长（之前 270° 会让它从底部往上走）。
          quarterTurns: 1,
          child: ReaderProgressBar(
            color: foregroundColor,
            ratio: progress,
            dotCount: 32,
            onChanged: onSeek,
            onChangeEnd: onSeekEnd,
          ),
        ),
      ),
    );
  }
}


/// 阅读设置面板内容（自绘底部面板，主题实时跟随系统/应用主题）。
class _ReaderSettingsPanel extends StatefulWidget {
  final ReaderScreenBloc bloc;
  final int fontSize;
  final ReaderSettings settings;
  final ReaderPaper paper;
  final void Function(ReaderPaper paper) onPaperChanged;
  final double bottomInset;

  const _ReaderSettingsPanel({
    required this.bloc,
    required this.fontSize,
    required this.settings,
    required this.paper,
    required this.onPaperChanged,
    required this.bottomInset,
  });

  @override
  State<_ReaderSettingsPanel> createState() => _ReaderSettingsPanelState();
}

class _ReaderSettingsPanelState extends State<_ReaderSettingsPanel> {
  late ReaderPaper paper = widget.paper;

  void _update(ReaderPaper next) {
    setState(() => paper = next);
    widget.onPaperChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final bloc = widget.bloc;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 10),
        Container(
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.onSurface.withValues(
                  alpha: 0.3,
                ),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        Flexible(
          child: SettingsSheet(
            fontSize: widget.fontSize,
            paper: paper,
            onPaperChanged: _update,
            settings: widget.settings,
            onFontSizeChanged: (v) {
              bloc.add(ReaderScreenFontSizeChanged(fontSize: v));
            },
            // 改完不自动关闭面板：用户自己点外部或返回关闭。
            onSettingsChanged: (settings) {
              bloc.add(ReaderScreenSettingsChanged(settings: settings));
            },
          ),
        ),
        // 不再留一条空白：菜单内容一直铺到面板底部
        SizedBox(height: widget.bottomInset),
      ],
    );
  }
}

/// 底部信息栏：独立监听屏幕尺寸/安全区，横屏时避让左右安全区。
///
/// 不放在阅读页的 buildLoadedScreen 里直接算：那条链路在旋转时不会重建
/// （MediaQuery 一直是竖屏值），所以这里自带 WidgetsBindingObserver。
class _ReaderBottomInfoBar extends StatefulWidget {
  final String chapterTitle;
  final int current;
  final int total;
  final bool showPageNumbers;

  const _ReaderBottomInfoBar({
    required this.chapterTitle,
    required this.current,
    required this.total,
    required this.showPageNumbers,
  });

  @override
  State<_ReaderBottomInfoBar> createState() => _ReaderBottomInfoBarState();
}

class _ReaderBottomInfoBarState extends State<_ReaderBottomInfoBar>
    with WidgetsBindingObserver {
  static const _channel = MethodChannel('com.qingnovel.masiro/files');
  double _nativeSide = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadNativeSide());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    if (!mounted) {
      return;
    }
    // 旋转后强制重建自己
    setState(() {});
  }

  Future<void> _loadNativeSide() async {
    if (!Platform.isAndroid) {
      return;
    }
    try {
      final value =
          await _channel.invokeMapMethod<String, Object?>('sideInsets');
      final left = (value?['left'] as num?)?.toDouble() ?? 0;
      final right = (value?['right'] as num?)?.toDouble() ?? 0;
      if (!mounted) {
        return;
      }
      final dpr = MediaQuery.of(context).devicePixelRatio;
      final inset = (left > right ? left : right) / dpr;
      if (mounted && inset.isFinite) {
        setState(() => _nativeSide = inset);
      }
    } catch (_) {
      // 拿不到就用兜底
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final isLandscape = mq.orientation == Orientation.landscape;
    final sideExtra = isLandscape
        ? (_nativeSide > 0 ? _nativeSide : 32.0)
        : 0.0;
    if (showDebugTools && getIt.isRegistered<Logger>()) {
      getIt<Logger>().i(
        'bottom-bar: land=$isLandscape '
        'w=${mq.size.width.toStringAsFixed(0)} '
        'h=${mq.size.height.toStringAsFixed(0)} '
        'native=${_nativeSide.toStringAsFixed(1)} '
        'extra=${sideExtra.toStringAsFixed(1)}',
      );
    }
    return Padding(
      padding: EdgeInsets.only(
        left: 16 + sideExtra,
        right: 16 + sideExtra,
        top: 6,
        // 页面已把底栏放在 safe.bottom 之上，这里不再重复加系统底部安全区
        bottom: 6,
      ),
      child: _BottomInfoRow(
        chapterTitle: widget.chapterTitle,
        current: widget.current,
        total: widget.total,
        showPageNumbers: widget.showPageNumbers,
      ),
    );
  }
}

/// 文内搜索面板。
///
/// 面板自己持有 TextEditingController 与结果列表，键盘弹出/收起导致 sheet
/// 重建时不会把输入和结果清空。跳转、选区和正文高亮由阅读页负责。
class _ChapterSearchSheet extends StatefulWidget {
  const _ChapterSearchSheet({
    required this.content,
    this.initialQuery,
  });

  final ChapterContent content;
  final String? initialQuery;

  @override
  State<_ChapterSearchSheet> createState() => _ChapterSearchSheetState();
}

class _ChapterSearchSheetState extends State<_ChapterSearchSheet> {
  late final TextEditingController _controller;
  var _keyword = '';
  var _results = const <ChapterSearchHit>[];

  @override
  void initState() {
    super.initState();
    final initial = (widget.initialQuery ?? '').trim();
    _controller = TextEditingController(text: initial);
    _keyword = initial;
    _results = findChapterSearchHits(widget.content, initial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _search(String raw) {
    final keyword = raw.trim();
    final next = findChapterSearchHits(widget.content, keyword);
    setState(() {
      _keyword = keyword;
      _results = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: TextField(
                controller: _controller,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: localizations.searchInChapter,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: _search,
                onSubmitted: _search,
              ),
            ),
            Expanded(
              child: _results.isEmpty
                  ? Center(
                      child: Text(
                        _controller.text.isEmpty
                            ? localizations.searchInChapterHint
                            : localizations.searchInChapterEmpty,
                      ),
                    )
                  : ListView.separated(
                      itemCount: _results.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final hit = _results[index];
                        return ListTile(
                          dense: true,
                          title: Text(
                            hit.snippet,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () {
                            final keyword = _keyword.trim();
                            if (keyword.isEmpty) {
                              return;
                            }
                            FocusScope.of(context).unfocus();
                            Navigator.of(context).pop(
                              _ChapterSearchSheetResult(
                                keyword: keyword,
                                hit: hit,
                              ),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 让「可选中文字」与「点击正文切换顶栏/底栏」共存：
/// - 点空白（未选中文字）：交给 onTap 切换 HUD；
/// - 有选中文字时点击：先清掉选中，不切换 HUD。
class TapAwareSelection extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;

  /// 选中文字后点「文内搜索」：带选中文字进入文内搜索。
  final ValueChanged<String>? onSearchSelection;
  final ValueChanged<Offset>? onSelectionTap;

  /// 选中文字后点「网络搜索」：用系统浏览器搜索选中文字。
  final ValueChanged<String>? onWebSearch;

  /// 选中状态变化（外层据此拦截返回键）。
  final ValueChanged<bool>? onSelectionChanged;

  /// 复制、搜索、分享之前对选中文字的处理。
  final String Function(String text)? textFilter;

  /// 正文是直排：手柄的拖动方向要转回来。
  final bool verticalWriting;

  /// 直排的列从左往右排。
  final bool mirroredColumns;

  const TapAwareSelection({
    super.key,
    required this.child,
    required this.onTap,
    this.onSearchSelection,
    this.onSelectionTap,
    this.onWebSearch,
    this.onSelectionChanged,
    this.textFilter,
    this.verticalWriting = false,
    this.mirroredColumns = false,
  });

  @override
  State<TapAwareSelection> createState() => TapAwareSelectionState();
}

class TapAwareSelectionState extends State<TapAwareSelection> {
  // 固定 key：不再通过重建 SelectionArea 清选区
  final _selectionKey = GlobalKey<SelectionAreaState>();
  LongPressGestureRecognizer? _mouseLongPress;
  var _hasSelection = false;
  var _everSelected = false;
  Offset? _downPosition;
  Duration? _downTimeStamp;

  /// 本次按下过程中是否产生/更新过选区。长按选词后抬手不能再当普通点击清掉选区。
  var _selectionDuringPointer = false;
  SelectableRegionState? _regionState;

  /// 当前选中的文字（不依赖剪贴板：鸿蒙上读剪贴板会拿到空值，
  /// 导致文内搜索/网络搜索/分享都变成「没有文字」而直接返回）。
  String _selectedText = '';

  late final _verticalDelegate =
      VerticalSelectionDelegate(mirrored: widget.mirroredColumns);

  /// 本次按下落在正文上（而不是选取手柄上）。
  var _contentPointer = -1;

  @override
  void initState() {
    super.initState();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onGlobalPointer);
  }

  /// 全局路由在正文的 Listener 之后执行，因此能分清按在正文还是手柄上。
  void _onGlobalPointer(PointerEvent event) {
    if (event is! PointerDownEvent || !widget.verticalWriting) {
      return;
    }
    if (event.pointer == _contentPointer || !_hasSelection) {
      _verticalDelegate.endHandleDrag();
    } else {
      _verticalDelegate.beginHandleDrag();
    }
  }

  /// 供外层（系统返回）调用：清掉当前选中。
  void clearSelection() {
    if (!_everSelected && !_hasSelection) {
      return;
    }
    _everSelected = false;
    _selectedText = '';
    final region = _regionState;
    if (region != null && region.mounted) {
      region.hideToolbar();
    }
    // SelectableRegion 失焦会清掉选区，这是最可靠的一步
    FocusManager.instance.primaryFocus?.unfocus();
    // 不要在这里重建内容：销毁带选区的 RenderObject 会让
    // SelectionContainer 拿到 null transform 抛异常（日志里的 FlutterError）。
    // 不要重建 SelectionArea（换 key 会销毁带选区的 RenderObject，
    // Flutter 的 SelectionContainer 会因此拿到 null transform 抛异常并卡一帧）。
    setState(() => _hasSelection = false);
    widget.onSelectionChanged?.call(false);
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onGlobalPointer);
    _verticalDelegate.dispose();
    _mouseLongPress?.dispose();
    super.dispose();
  }

  /// 鼠标长按选字。SelectableRegion 的长按只认触摸和手写笔，这里给鼠标
  /// 加一个识别器，直接沿用它自己的长按处理（选词、拖动延伸、弹出菜单）。
  void _trackMouseLongPress(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.mouse ||
        event.buttons != kPrimaryButton ||
        _everSelected ||
        _hasSelection) {
      return;
    }
    final region = _selectionKey.currentState?.selectableRegion;
    if (region == null) {
      return;
    }
    GestureRecognizerFactory? factory;
    void visit(Element element) {
      if (factory != null) {
        return;
      }
      final widget = element.widget;
      if (widget is RawGestureDetector) {
        factory = widget.gestures[LongPressGestureRecognizer];
      }
      element.visitChildren(visit);
    }

    region.context.visitChildElements(visit);
    final longPress = factory;
    if (longPress == null) {
      return;
    }
    final recognizer = _mouseLongPress ??= LongPressGestureRecognizer(
      debugOwner: this,
      supportedDevices: const {PointerDeviceKind.mouse},
    );
    longPress.initializer(recognizer);
    recognizer.addPointer(event);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        _contentPointer = event.pointer;
        _trackMouseLongPress(event);
        _downPosition = event.position;
        _downTimeStamp = event.timeStamp;
        _selectionDuringPointer = false;
      },
      onPointerUp: (event) {
        final start = _downPosition;
        final downTime = _downTimeStamp;
        final selectionDuringPointer = _selectionDuringPointer;
        _downPosition = null;
        _downTimeStamp = null;
        _selectionDuringPointer = false;
        if (start == null) {
          return;
        }
        // 移动超过 12px 视为滑动/拖动选择，不算点击
        if ((event.position - start).distance > 12) {
          return;
        }
        // 长按选择文字时，SelectableRegion 在手指还按着时就已经产生选区，
        // 随后抬手会走到这里。以前无条件 clearSelection()，刚选中的文字
        // 会在松手瞬间被清掉（日志里 selection=true 后几十毫秒就 false）。
        // 本次手势产生过选区，或按得够久，都说明这不是一次普通点击。
        final longPress = downTime != null &&
            event.timeStamp - downTime >= kLongPressTimeout;
        if (selectionDuringPointer || longPress) {
          if (showDebugTools &&
              getIt.isRegistered<Logger>() &&
              (_everSelected || _hasSelection)) {
            getIt<Logger>().i(
              'reader-gesture: keep selection on pointer up '
              'selectionDuringPointer=$selectionDuringPointer '
              'longPress=$longPress',
            );
          }
          return;
        }
        if (_everSelected || _hasSelection) {
          clearSelection();
          return;
        }
        if (ChapterEndComments.ownsPointer(event.pointer) ||
            LinkedRubyText.ownsPointer(event.pointer)) {
          return;
        }
        widget.onTap();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 有选中时，正文不接受点击：否则这一次点击会同时触发
          // 「取消选中」和「呼出顶栏/翻页」。
          AbsorbPointer(
            absorbing: _everSelected || _hasSelection,
            child: Actions(
              // Ctrl+C 也走 textFilter。
              actions: widget.textFilter == null
                  ? const {}
                  : {
                      CopySelectionTextIntent:
                          CallbackAction<CopySelectionTextIntent>(
                        onInvoke: (_) => _copySelectedText(),
                      ),
                    },
              child: SelectionArea(
        key: _selectionKey,
        contextMenuBuilder: (context, state) =>
            _buildContextMenu(context, state),
        onSelectionChanged: (value) {
          // 注意：SelectableRegion 在单击文字后会把选区「折叠」成一个光标，
          // 此时仍会回调一个非 null 的 SelectedContent（plainText 为空）。
          // 之前把它当成真的选中了文字，_everSelected/_hasSelection 变为 true，
          // AbsorbPointer 就会把后续所有滑动吞掉，表现为“要点几下、等一会儿才能滑”。
          // 只有选到了非空文字才算选中。
          final text = value?.plainText ?? '';
          final has = text.isNotEmpty;
          if (has) {
            _everSelected = true;
            _selectedText = widget.textFilter?.call(text) ?? text;
            if (_downPosition != null) {
              _selectionDuringPointer = true;
            }
          }
          if (has != _hasSelection) {
            setState(() => _hasSelection = has);
            widget.onSelectionChanged?.call(has);
          }
        },
        child: SelectionContainer(
          // 始终包一层，切换横排、直排时不会重建正文。
          delegate: _verticalDelegate..mirrored = widget.mirroredColumns,
          child: RepaintBoundary(child: widget.child),
        ),
              ),
            ),
          ),
          if (_everSelected || _hasSelection)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) {
                  clearSelection();
                  widget.onSelectionTap?.call(details.localPosition);
                },
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _copySelectedText() async {
    if (_selectedText.isNotEmpty) {
      await Clipboard.setData(ClipboardData(text: _selectedText));
    }
  }

  /// 选中文字的菜单：复制 / 全选 / 文内搜索（鸿蒙再加系统分享）。
  Widget _buildContextMenu(
    BuildContext context,
    SelectableRegionState state,
  ) {
    _regionState = state;
    // 菜单出现即说明有选中，标记下来，点空白/返回时才能可靠地取消选中
    _everSelected = true;
    Future<String> selectedText() async {
      if (_selectedText.isNotEmpty) {
        return _selectedText;
      }
      // 兜底：实在拿不到时再试剪贴板
      // ignore: deprecated_member_use
      state.copySelection(SelectionChangedCause.toolbar);
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      return data?.text ?? '';
    }

    // 阅读页的 Theme 被纸张色覆盖过，选中菜单会跟着变成纸色（偏黄）。
    // 这里按应用主题（种子色）重建一层，让菜单恢复成软件主题色。
    final localizations = context.localizations();
    final base = Theme.of(context);
    final scheme = ColorScheme.fromSeed(
      seedColor: base.colorScheme.primary,
      brightness: base.brightness,
    );
    return Theme(
      data: base.copyWith(
        colorScheme: scheme,
        canvasColor: scheme.surfaceContainer,
        textTheme: base.textTheme.apply(
          bodyColor: scheme.onSurface,
          displayColor: scheme.onSurface,
        ),
      ),
      child: AdaptiveTextSelectionToolbar.buttonItems(
      anchors: state.contextMenuAnchors,
      buttonItems: [
        ContextMenuButtonItem(
          label: localizations.copyText,
          onPressed: () {
            if (widget.textFilter != null) {
              state.hideToolbar();
              _copySelectedText();
              return;
            }
            // ignore: deprecated_member_use
            state.copySelection(SelectionChangedCause.toolbar);
          },
        ),
        ContextMenuButtonItem(
          label: localizations.selectAll,
          onPressed: () => state.selectAll(SelectionChangedCause.toolbar),
        ),
        if (widget.onSearchSelection != null)
          ContextMenuButtonItem(
            label: localizations.searchInChapter,
            onPressed: () async {
              state.hideToolbar();
              final text = await selectedText();
              if (text.isNotEmpty) {
                widget.onSearchSelection!(text);
              }
            },
          ),
        if (widget.onWebSearch != null)
          ContextMenuButtonItem(
            label: localizations.searchWeb,
            onPressed: () async {
              state.hideToolbar();
              final text = await selectedText();
              if (text.isNotEmpty) {
                widget.onWebSearch!(text);
              }
            },
          ),
        ContextMenuButtonItem(
            label: localizations.share,
            onPressed: () async {
              state.hideToolbar();
              await shareText(
                await selectedText(),
                copiedMessage: localizations.copied,
              );
            },
          ),
        ],
      ),
    );
  }
}

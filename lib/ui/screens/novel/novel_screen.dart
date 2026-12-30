import 'dart:async';
import 'dart:math' as math;

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/global/novel_detail_background_cubit.dart';
import 'package:masiro/bloc/global/novel_detail_background_top_cubit.dart';
import 'package:masiro/bloc/screen/novel/novel_screen_bloc.dart';
import 'package:masiro/bloc/screen/novel/novel_screen_event.dart';
import 'package:masiro/bloc/screen/novel/novel_screen_state.dart';
import 'package:masiro/data/repository/history_repository.dart';
import 'package:masiro/data/repository/home_widget_service.dart';
import 'package:masiro/data/repository/model/failure.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';
import 'package:masiro/data/repository/model/volume.dart';
import 'package:masiro/data/repository/novel_blacklist_store.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/body_text.dart';
import 'package:masiro/misc/chapter.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/desktop_shortcut.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/offline_download.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/share.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/screens/novel/download_chapter_sheet.dart';
import 'package:masiro/ui/screens/novel/expandable_brief.dart';
import 'package:masiro/ui/screens/novel/novel_header.dart';
import 'package:masiro/ui/screens/novel/volume_list.dart';
import 'package:masiro/ui/widgets/detail_cover_background.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
import 'package:masiro/ui/widgets/refreshable_error_view.dart';
import 'package:masiro/ui/widgets/share_icon_button.dart';

/// 作品信息与简介共用宽度的下限。
const double _minDetailWidth = 600;

class NovelScreen extends StatefulWidget {
  final int novelId;

  const NovelScreen({super.key, required this.novelId});

  @override
  State<NovelScreen> createState() => _NovelScreenState();
}

class _NovelScreenState extends State<NovelScreen> {
  bool _isFavoriteToggled = false;
  int? _historyRecordedNovelId;
  bool _blacklistReady = false;
  final GlobalKey _novelHeaderKey = GlobalKey();
  double? _novelHeaderHeight;
  double? _briefFullHeight;
  final ScrollController _scrollController = ScrollController();
  bool _showBackToTop = false;
  double _upwardScrollDistance = 0;
  static const _backToTopHideDistance = 24.0;
  late bool _chapterOrderReversed;

  @override
  void initState() {
    super.initState();
    _chapterOrderReversed =
        PreferencesRepository().novelChapterOrderReversed(widget.novelId);
    NovelBlacklistStore.instance.addListener(_onBlacklistChanged);
    unawaited(
      NovelBlacklistStore.instance.ensureLoaded().whenComplete(() {
        if (mounted) {
          setState(() => _blacklistReady = true);
        }
      }),
    );
  }

  @override
  void dispose() {
    NovelBlacklistStore.instance.removeListener(_onBlacklistChanged);
    _scrollController.dispose();
    super.dispose();
  }

  void _onBlacklistChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _setBackToTop(bool visible) {
    if (_showBackToTop == visible || !mounted) {
      return;
    }
    if (!visible) {
      _upwardScrollDistance = 0;
    }
    setState(() => _showBackToTop = visible);
  }

  Future<void> _scrollToTop() async {
    if (!_scrollController.hasClients) {
      return;
    }
    await _scrollController.animateTo(
      0,
      duration: motionDuration(context, const Duration(milliseconds: 300)),
      curve: Curves.easeOutCubic,
    );
    _setBackToTop(false);
  }

  void _toggleChapterOrder() {
    setState(() => _chapterOrderReversed = !_chapterOrderReversed);
    unawaited(
      PreferencesRepository()
          .setNovelChapterOrderReversed(widget.novelId, _chapterOrderReversed),
    );
  }

  List<Volume> _displayVolumes(List<Volume> volumes) {
    if (!_chapterOrderReversed) {
      return volumes;
    }
    return [
      for (final volume in volumes.reversed)
        Volume(
          id: volume.id,
          title: volume.title,
          chapters: volume.chapters.reversed.toList(),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (!_blacklistReady) {
      return const Material(
        child: SafeArea(child: Center(child: AppLoadingIndicator())),
      );
    }
    if (NovelBlacklistStore.instance.contains(widget.novelId)) {
      return SafeArea(child: _buildBlockedScreen());
    }
    return Material(
      child: BlocProvider(
        create: (context) => NovelScreenBloc(novelId: widget.novelId)
          ..add(NovelScreenRefreshed()),
        child: BlocBuilder<NovelScreenBloc, NovelScreenState>(
          builder: (context, state) {
            switch (state) {
              case NovelScreenInitialState():
                return const SafeArea(child: Center(child: AppLoadingIndicator()));
              case NovelScreenErrorState():
                return SafeArea(child: buildErrorScreen(context, state));
              case NovelScreenLoadedState():
                return buildLoadedScreen(context, state);
            }
          },
        ),
      ),
    );
  }

  Widget _buildBlockedScreen() {
    final entry = NovelBlacklistStore.instance.entryFor(widget.novelId);
    final title = entry?.title ?? '';
    return Scaffold(
      appBar: AppBar(title: const Text('已屏蔽')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.block_rounded, size: 56),
              const SizedBox(height: 16),
              Text(
                title.isEmpty ? '这本小说已被屏蔽' : '《$title》已被屏蔽',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              const Text('取消屏蔽后可重新查看。'),
              const SizedBox(height: 20),
              FilledButton.tonal(
                onPressed: () {
                  unawaited(
                    NovelBlacklistStore.instance
                        .unblock(widget.novelId)
                        .then((_) {
                      HomeWidgetService.instance.scheduleUpdate();
                    }),
                  );
                },
                child: const Text('取消屏蔽'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 加载失败页：断网等情况下也能下拉刷新重试，和首页/收藏页保持一致。
  Widget buildErrorScreen(
    BuildContext context,
    NovelScreenErrorState state,
  ) {
    final bloc = context.read<NovelScreenBloc>();
    return RefreshableErrorView(
      onRefresh: () async {
        bloc.add(NovelScreenRefreshed());
      },
      failure: state.failure,
    );
  }

  Widget buildLoadedScreen(BuildContext context, NovelScreenLoadedState state) {
    final novelDetail = state.novelDetail;
    final header = novelDetail.header;
    final volumes = novelDetail.volumes;
    final lastReadChapterId = novelDetail.lastReadChapterId;
    _recordHistory(novelDetail);
    final isFavorite = header.isFavorite;
    final coverBackground =
        context.watch<NovelDetailBackgroundCubit>().state;
    final topExtensionEnabled = coverBackground &&
        context.watch<NovelDetailBackgroundTopCubit>().state;

    return Scaffold(
      extendBodyBehindAppBar: topExtensionEnabled,
      appBar: buildAppBar(
        context,
        isFavorite,
        novelDetail,
        topExtensionEnabled,
      ),
      bottomNavigationBar: state.refreshFailure == null
          ? null
          : _CachedDetailNotice(
              failure: state.refreshFailure!,
              savedAt: state.savedAt,
              onRetry: () =>
                  context.read<NovelScreenBloc>().add(NovelScreenRefreshed()),
            ),
      body: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) {
            return;
          }
          _backToPrevScreen(context);
        },
        child: buildBody(
          context,
          novelDetail,
          coverBackground: coverBackground,
          topExtensionEnabled: topExtensionEnabled,
        ),
      ),
      floatingActionButton: buildFloatingActionButton(
        volumes,
        lastReadChapterId,
        context,
        novelTitle: header.title,
        coverUrl: header.coverImg.toUrl(),
      ),
    );
  }

  PreferredSizeWidget buildAppBar(
    BuildContext context,
    bool isFavorite,
    NovelDetail novelDetail,
    bool topExtensionEnabled,
  ) {
    final bloc = context.read<NovelScreenBloc>();
    final localizations = context.localizations();
    final themeIsDark = Theme.of(context).brightness == Brightness.dark;
    final statusIconsLight = topExtensionEnabled || themeIsDark;
    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarContrastEnforced: false,
      statusBarIconBrightness: statusIconsLight
          ? Brightness.light
          : Brightness.dark,
      statusBarBrightness: statusIconsLight ? Brightness.dark : Brightness.light,
      systemNavigationBarIconBrightness: themeIsDark
          ? Brightness.light
          : Brightness.dark,
    );

    final appBar = AppBar(
      // 详情页滚动时不要让顶栏变色（与阅读页保持一致）：
      // Material 3 默认会在内容滚到下方时叠加 surfaceTint，导致顶栏变深、
      // 而 SafeArea 区域颜色不变，出现一条割裂的色差。
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      foregroundColor: topExtensionEnabled ? Colors.white : null,
      iconTheme:
          topExtensionEnabled ? const IconThemeData(color: Colors.white) : null,
      actionsIconTheme:
          topExtensionEnabled ? const IconThemeData(color: Colors.white) : null,
      titleTextStyle: topExtensionEnabled
          ? Theme.of(context).textTheme.titleLarge?.copyWith(color: Colors.white)
          : null,
      systemOverlayStyle: overlayStyle,
      // 顶栏背景改为透明：状态栏那块由外层 Material 绘制，
      // AppBar 默认用 surfaceContainer 会更深，两者拼在一起就成了色差。
      backgroundColor: Colors.transparent,
      leading: IconButton(
        onPressed: () => _backToPrevScreen(context),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      title: Text(localizations.detail),
      actions: [
        IconButton(
          tooltip: '下载',
          onPressed: () => _openDownloadDialog(context, novelDetail),
          icon: const Icon(Icons.download_rounded),
        ),
        ShareIconButton(
          onPressed: () => _shareNovel(context),
          onLongPress: () => pinDesktopShortcut(
            context,
            shortcutId: 'novel-${widget.novelId}',
            label: novelDetail.header.title,
            route: 'masiro://novel?novel_id=${widget.novelId}',
            iconUrl: novelDetail.header.coverImg,
          ),
        ),
        IconButton(
          onPressed: () {
            bloc.add(
              isFavorite
                  ? NovelScreenNovelUnfavorited()
                  : NovelScreenNovelFavorited(),
            );
            _isFavoriteToggled = true;
          },
          icon: Icon(
            isFavorite ? Icons.favorite : Icons.favorite_outline_outlined,
          ),
        ),
      ],
    );
    return PreferredSize(
      preferredSize: appBar.preferredSize,
      child: SafeArea(
        top: false,
        bottom: false,
        child: appBar,
      ),
    );
  }

  Future<void> _openDownloadDialog(
    BuildContext context,
    NovelDetail novelDetail,
  ) async {
    final selection = await showModalBottomSheet<DownloadChapterSelection>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => DownloadChapterSheet(
        novelId: widget.novelId,
        novel: novelDetail,
      ),
    );
    if (selection == null || !context.mounted) {
      return;
    }
    try {
      final started = await OfflineDownloadManager.instance.enqueue(
        novelId: widget.novelId,
        novel: novelDetail,
        chapterIds: selection.chapterIds,
        includeImages: selection.includeImages,
      );
      if (!context.mounted) {
        return;
      }
      (started ? '已加入下载' : '这些章节已经下载').toast();
    } catch (_) {
      if (context.mounted) {
        '加入下载失败'.toast();
      }
    }
  }

  /// 分享作品：手机走系统分享，桌面复制链接。
  Future<void> _shareNovel(BuildContext context) async {
    final bloc = context.read<NovelScreenBloc>();
    final state = bloc.state;
    final title = state is NovelScreenLoadedState
        ? state.novelDetail.header.title
        : '';
    final link = novelShareLink(widget.novelId);
    final text = title.isEmpty ? link : '$title $link';
    final shared = await trySystemShare(text);
    if (shared || !context.mounted) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: link));
    if (!context.mounted) {
      return;
    }
    '已复制链接：$link'.toast();
  }

  /// 记录到本地打开记录（只在本页首次加载完成时写一次）。
  void _recordHistory(NovelDetail detail) {
    if (_historyRecordedNovelId == widget.novelId) {
      return;
    }
    _historyRecordedNovelId = widget.novelId;
    unawaited(_saveOpenHistory(detail));
  }

  Future<void> _saveOpenHistory(NovelDetail detail) async {
    try {
      final user = await getIt<UserRepository>().getCurrentUser();
      final header = detail.header;
      await HistoryRepository().recordNovelOpen(
        userId: user?.userId ?? defaultUserId,
        novelId: widget.novelId,
        title: header.title,
        coverUrl: header.coverImg.toUrl(),
      );
    } catch (error) {
      if (getIt.isRegistered<Logger>()) {
        getIt<Logger>().w('record novel open history failed: $error');
      }
    }
  }

  /// 上次读到的章节标题（找不到就返回 null）。
  String? _lastReadChapterTitle(NovelDetail detail) {
    final targetId = detail.lastReadChapterId;
    if (targetId <= 0) {
      return null;
    }
    for (final volume in detail.volumes) {
      for (final chapter in volume.chapters) {
        if (chapter.id == targetId) {
          return chapter.title;
        }
      }
    }
    return null;
  }

  Widget buildBody(
    BuildContext context,
    NovelDetail novelDetail, {
    required bool coverBackground,
    required bool topExtensionEnabled,
  }) {
    final bloc = context.read<NovelScreenBloc>();
    final header = novelDetail.header;
    final volumes = novelDetail.volumes;
    final lastReadChapterId = novelDetail.lastReadChapterId;

    final safePadding = MediaQuery.paddingOf(context);
    final topExtension =
        topExtensionEnabled ? safePadding.top + kToolbarHeight : 0.0;
    final contentWidth = _detailContentWidth(context, safePadding);
    final sharedWidth = _detailSharedWidth(
      context,
      header.brief,
      contentWidth,
    );

    return SafeArea(
      top: false,
      left: false,
      right: false,
      bottom: true,
      child: EasyRefresh(
        header: classicHeader(context),
        onRefresh: () async {
          bloc.add(NovelScreenRefreshed());
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification.depth != 0) {
              return false;
            }
            if (notification is ScrollUpdateNotification) {
              final delta = notification.scrollDelta ?? 0;
              if (delta > 0) {
                _upwardScrollDistance = 0;
                _setBackToTop(true);
              } else if (delta < 0 && _showBackToTop) {
                final metrics = notification.metrics;
                final atBottom =
                    metrics.pixels >= metrics.maxScrollExtent - 0.5;
                // 到底后的回弹/惯性回弹不是用户主动往回滚，不能藏按钮。
                if (atBottom && notification.dragDetails == null) {
                  return false;
                }
                _upwardScrollDistance += -delta;
                if (_upwardScrollDistance >= _backToTopHideDistance) {
                  _setBackToTop(false);
                }
              }
            } else if (notification is ScrollEndNotification) {
              // 停止滚动时只清累计值，不主动隐藏已经显示的按钮。
              _upwardScrollDistance = 0;
            }
            return false;
          },
          child: ListView(
            controller: _scrollController,
            padding: EdgeInsets.zero,
            children: [
              _buildDetailTop(
                context,
                novelDetail,
                coverBackground,
                safePadding,
                topExtension,
                contentWidth: contentWidth,
                sharedWidth: sharedWidth,
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  20 + safePadding.left,
                  0,
                  20 + safePadding.right,
                  20,
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: sharedWidth,
                    child: VolumeList(
                      volumes: _displayVolumes(volumes),
                      lastReadChapterId: lastReadChapterId,
                      reversed: _chapterOrderReversed,
                      onToggleOrder: _toggleChapterOrder,
                      onTap: (chapter, volume) async {
                        await _readChapter(
                          context,
                          chapter.novelId,
                          chapter.id,
                          novelTitle: header.title,
                          coverUrl: header.coverImg.toUrl(),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _measureHeader() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final box =
          _novelHeaderKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) {
        return;
      }
      final height = box.size.height;
      if (_novelHeaderHeight == null ||
          (_novelHeaderHeight! - height).abs() > 0.5) {
        setState(() => _novelHeaderHeight = height);
      }
    });
  }

  void _handleBriefFullHeight(double height) {
    if (!mounted) {
      return;
    }
    if (_briefFullHeight == null ||
        (_briefFullHeight! - height).abs() > 0.5) {
      setState(() => _briefFullHeight = height);
    }
  }

  double _detailContentWidth(BuildContext context, EdgeInsets safePadding) {
    return MediaQuery.sizeOf(context).width -
        (20 + safePadding.left) -
        (20 + safePadding.right);
  }

  double _detailSharedWidth(
    BuildContext context,
    String brief,
    double contentWidth,
  ) {
    final briefWidth = _measureBriefWidth(context, brief, contentWidth);
    // 简介很短时不能把上面的作品信息也挤窄。
    return briefWidth > 0
        ? math.max(briefWidth, math.min(contentWidth, _minDetailWidth))
        : contentWidth;
  }

  double _measureBriefWidth(
    BuildContext context,
    String brief,
    double availableWidth,
  ) {
    if (availableWidth <= 0) {
      return 0;
    }
    final style = context.textTheme().bodyLarge?.enlarged;
    if (style == null) {
      return availableWidth;
    }
    final painter = TextPainter(
      text: TextSpan(
        text: ZhConversion.convert(brief),
        style: style,
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: null,
    )..layout(maxWidth: availableWidth);
    final width = painter.width;
    if (width <= 0) {
      return availableWidth;
    }
    return width.clamp(0.0, availableWidth).toDouble();
  }

  Widget _buildDetailTop(
    BuildContext context,
    NovelDetail novelDetail,
    bool coverBackground,
    EdgeInsets safePadding,
    double topExtension, {
    required double contentWidth,
    required double sharedWidth,
  }) {
    final header = novelDetail.header;
    _measureHeader();
    final centeringLeft = coverBackground
        ? ((contentWidth - sharedWidth) / 2)
            .clamp(0.0, contentWidth)
            .toDouble()
        : 0.0;
    final centeringRight = centeringLeft;
    final content = Padding(
      padding: EdgeInsets.fromLTRB(
        20 + safePadding.left,
        20 + topExtension,
        20 + safePadding.right,
        20,
      ),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            SizedBox(
              width: sharedWidth,
              child: NovelHeader(
                key: _novelHeaderKey,
                header: header,
                lastReadChapterTitle: _lastReadChapterTitle(novelDetail),
                onCoverBackground: coverBackground,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: sharedWidth,
              child: ExpandableBrief(
                brief: header.brief,
                onCoverBackground: coverBackground,
                onFullHeight: _handleBriefFullHeight,
                maskLeftBleed: coverBackground
                    ? 20 + safePadding.left + centeringLeft
                    : 0,
                maskRightBleed: coverBackground
                    ? 20 + safePadding.right + centeringRight
                    : 0,
                maskBottomBleed: coverBackground ? 20 : 0,
              ),
            ),
          ],
        ),
      ),
    );
    if (!coverBackground) {
      return content;
    }

    final fullHeight = _novelHeaderHeight == null || _briefFullHeight == null
        ? null
        : _novelHeaderHeight! + 20 + _briefFullHeight! + 40 + topExtension;
    return ClipRect(
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          if (fullHeight == null)
            const Positioned.fill(
              child: ColoredBox(color: Color(0xFF1E1E1E)),
            )
          else
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: fullHeight,
              child: DetailCoverBackground(
                url: header.coverImg.toUrl(),
              ),
            ),
          content,
        ],
      ),
    );
  }

  Widget buildFloatingActionButton(
    List<Volume> volumes,
    int lastReadChapterId,
    BuildContext context, {
    required String novelTitle,
    required String coverUrl,
  }) {
    final localizations = context.localizations();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 56,
          height: 56,
          child: IgnorePointer(
            ignoring: !_showBackToTop,
            child: AnimatedOpacity(
              opacity: _showBackToTop ? 1 : 0,
              duration:
                  motionDuration(context, const Duration(milliseconds: 160)),
              child: AnimatedScale(
                scale: _showBackToTop ? 1 : 0.85,
                duration:
                    motionDuration(context, const Duration(milliseconds: 160)),
                child: FloatingActionButton(
                  heroTag: null,
                  tooltip: localizations.backToTop,
                  onPressed: _scrollToTop,
                  child: const Icon(Icons.vertical_align_top_rounded),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        FloatingActionButton(
          heroTag: null,
          tooltip: localizations.startReading,
          child: const Icon(Icons.chrome_reader_mode_rounded),
          onPressed: () async {
            final firstChapter = volumes.firstOrNull?.chapters.firstOrNull;
            final lastReadChapter = getChapterFromVolumes(
              volumes,
              lastReadChapterId,
            );
            final chapter = lastReadChapter ?? firstChapter;
            if (chapter == null) {
              return;
            }
            await _readChapter(
              context,
              chapter.novelId,
              chapter.id,
              novelTitle: novelTitle,
              coverUrl: coverUrl,
            );
          },
        ),
        const SizedBox(height: 10),
        FloatingActionButton(
          heroTag: null,
          tooltip: localizations.novelComments,
          onPressed: () {
            context.push(
              RoutePath.comments,
              extra: {'novelId': widget.novelId},
            );
          },
          child: const Icon(Icons.comment),
        ),
      ],
    );
  }

  Future<void> _readChapter(
    BuildContext context,
    int novelId,
    int chapterId, {
    String? novelTitle,
    String? coverUrl,
  }) async {
    final bloc = context.read<NovelScreenBloc>();
    final int? lastReadChapterId = await context.push(
      RoutePath.reader,
      extra: {
        'novelId': novelId,
        'chapterId': chapterId,
        'novelTitle': novelTitle,
        'coverUrl': coverUrl,
      },
    );
    bloc.add(NovelScreenChapterRead(chapterId: lastReadChapterId ?? chapterId));
  }

  void _backToPrevScreen(BuildContext context) {
    context.pop(_isFavoriteToggled);
  }
}

/// 刷新失败、页面显示的是之前保存的内容时，在底部说明原因。
class _CachedDetailNotice extends StatelessWidget {
  const _CachedDetailNotice({
    required this.failure,
    required this.savedAt,
    required this.onRetry,
  });

  final Failure failure;
  final DateTime? savedAt;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final scheme = Theme.of(context).colorScheme;
    final time = savedAt?.toLocal();
    final material = MaterialLocalizations.of(context);
    return Material(
      color: scheme.surfaceContainerHighest,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
          child: Row(
            children: [
              const Icon(Icons.cloud_off_rounded, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  [
                    failure.localizedMessage(localizations),
                    if (time != null)
                      localizations.novelDetailCachedAt(
                        '${material.formatShortDate(time)} '
                        '${material.formatTimeOfDay(TimeOfDay.fromDateTime(time))}',
                      ),
                  ].join('\n'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              TextButton(
                onPressed: onRetry,
                child: Text(localizations.retry),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

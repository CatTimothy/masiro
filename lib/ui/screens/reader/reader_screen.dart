import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/screen/reader/reader_screen_bloc.dart';
import 'package:masiro/bloc/screen/reader/reader_screen_event.dart';
import 'package:masiro/bloc/screen/reader/reader_screen_state.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/chapter.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/ui/screens/reader/bottom_bar.dart';
import 'package:masiro/ui/screens/reader/chapter_content_horizontal.dart';
import 'package:masiro/ui/screens/reader/chapter_content_scroll.dart';
import 'package:masiro/ui/screens/reader/payment_detail.dart';
import 'package:masiro/ui/screens/reader/settings_sheet.dart';
import 'package:masiro/ui/screens/reader/top_bar.dart';
import 'package:masiro/ui/widgets/error_message.dart';

class ReaderScreen extends StatefulWidget {
  final int novelId;
  final int chapterId;

  const ReaderScreen({
    super.key,
    required this.novelId,
    required this.chapterId,
  });

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  int? _lastReadChapterIdForPopResult;

  /// 章节边界翻页的节流，避免一次滑动触发多次切章。
  DateTime? _lastBoundaryAt;

  /// 左右翻页的页码信息，用于底部进度条。
  int _pageIndex = 0;
  int _pageCount = 0;

  /// 每章一个 key：AnimatedSwitcher 过渡期间新旧两章会同时在树上，
  /// 共用一个 GlobalKey 会触发「Multiple widgets used the same GlobalKey」，
  /// 表现就是页数/内容串到上一章。
  final Map<int, GlobalKey<ChapterContentHorizontalState>> _horizontalKeys = {};

  GlobalKey<ChapterContentHorizontalState> _keyForChapter(int chapterId) {
    if (_horizontalKeys.length > 3) {
      _horizontalKeys.remove(_horizontalKeys.keys.first);
    }
    return _horizontalKeys.putIfAbsent(
      chapterId,
      () => GlobalKey<ChapterContentHorizontalState>(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) {
              return;
            }
            _backToPrevScreen(context);
          },
          child: BlocProvider(
            create: (_) => ReaderScreenBloc(novelId: widget.novelId)
              ..add(
                ReaderScreenChapterDetailRequested(chapterId: widget.chapterId),
              ),
            child: BlocBuilder<ReaderScreenBloc, ReaderScreenState>(
              builder: (context, state) {
                switch (state) {
                  case ReaderScreenInitialState():
                    return const Center(child: CircularProgressIndicator());
                  case ReaderScreenErrorState():
                    return buildReaderError(context, state);
                  case ReaderScreenLoadedState():
                    return buildLoadedScreen(context, state);
                }
              },
            ),
          ),
        ),
      ),
    );
  }

  /// 阅读页加载失败时可下拉重试（与首页/收藏页一致）。
  Widget buildReaderError(
    BuildContext context,
    ReaderScreenErrorState state,
  ) {
    final bloc = context.read<ReaderScreenBloc>();
    return EasyRefresh(
      header: classicHeader(context),
      onRefresh: () async {
        bloc.add(
          ReaderScreenChapterDetailRequested(chapterId: widget.chapterId),
        );
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          SizedBox(height: MediaQuery.sizeOf(context).height * 0.2),
          ErrorMessage(failure: state.failure),
        ],
      ),
    );
  }

  Widget buildLoadedScreen(
    BuildContext context,
    ReaderScreenLoadedState state,
  ) {
    final bloc = context.read<ReaderScreenBloc>();
    final chapterDetail = state.chapterDetail;
    final isHudVisible = state.isHudVisible;
    final fontSize = state.fontSize;

    final volumes = chapterDetail.volumes;
    final chapterId = chapterDetail.chapterId;
    final nextChapter = getNextChapter(volumes, chapterId);
    final prevChapter = getPreviousChapter(volumes, chapterId);

    return Stack(
      children: [
        SizedBox.expand(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            child: KeyedSubtree(
            // 章节或阅读方向变化时都做一次淡入淡出，避免硬切。
            key: ValueKey<String>(
                '$chapterId-${state.readerSettings.direction.name}',
              ),
              child: buildReaderContent(
                context,
                state,
                prevChapter?.id,
                nextChapter?.id,
              ),
            ),
          ),
        ),
        TopBar(
          title: chapterDetail.title,
          isVisible: isHudVisible,
          onNavigateBack: () => _backToPrevScreen(context),
        ),
        BottomBar(
          isVisible: isHudVisible,
          prevChapterId: prevChapter?.id,
          nextChapterId: nextChapter?.id,
          onNavigateTo: (targetId) {
            _lastReadChapterIdForPopResult = targetId;
            final isNext = nextChapter?.id == targetId;
            bloc.add(
              ReaderScreenChapterNavigated(
                chapterId: targetId,
                startAtBeginning: isNext,
                startAtEnd: !isNext,
              ),
            );
          },
          onSettingsClicked: () {
            showModalBottomSheet<void>(
              showDragHandle: true,
              context: context,
              builder: (BuildContext context) {
                return SettingsSheet(
                  fontSize: fontSize,
                  settings: state.readerSettings,
                  onFontSizeChanged: (v) {
                    bloc.add(ReaderScreenFontSizeChanged(fontSize: v));
                  },
                  onDirectionChanged: (direction, perNovel) {
                    bloc.add(
                      ReaderScreenDirectionChanged(
                        direction: direction,
                        perNovel: perNovel,
                      ),
                    );
                  },
                  onAutoNextChapterChanged: (enabled) {
                    bloc.add(
                      ReaderScreenAutoNextChapterChanged(enabled: enabled),
                    );
                  },
                  onMarginsChanged: (horizontal, vertical) {
                    bloc.add(
                      ReaderScreenMarginsChanged(
                        horizontal: horizontal,
                        vertical: vertical,
                      ),
                    );
                  },
                );
              },
            );
          },
          onCommentClicked: () {
            context.push(
              RoutePath.comments,
              extra: {'chapterId': chapterId},
            );
          },
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: isHudVisible
              ? bottomBarHeight + MediaQuery.of(context).padding.bottom + 4
              : MediaQuery.of(context).padding.bottom + 8,
          child: _BottomInfoRow(
            chapterTitle: chapterDetail.title,
            current: _pageIndex,
            total: _pageCount,
            showPageNumbers: state.readerSettings.direction.isHorizontal,
          ),
        ),
        if (isHudVisible)
          Positioned(
            left: 12,
            right: 12,
            bottom: bottomBarHeight + MediaQuery.of(context).padding.bottom + 4,
            child: _ReaderFooterStrip(
              chapterTitle: chapterDetail.title,
              onChapterListClicked: () =>
                  _showChapterList(context, state),
              pageIndex: _pageIndex,
              pageCount: _pageCount,
              showProgress: state.readerSettings.direction.isHorizontal,
              onSeek: (page) =>
                  _keyForChapter(chapterId).currentState?.seekToPage(page),
            ),
          ),
      ],
    );
  }

  /// 读到章节末尾/开头继续翻页时，按设置切到下一章/上一章。
  void _onBoundary(
    BuildContext context,
    ReaderScreenLoadedState state,
    bool next,
    int? prevChapterId,
    int? nextChapterId,
  ) {
    if (!state.readerSettings.autoNextChapter) {
      return;
    }
    final now = DateTime.now();
    if (_lastBoundaryAt != null &&
        now.difference(_lastBoundaryAt!).inMilliseconds < 1000) {
      return;
    }
    final targetId = next ? nextChapterId : prevChapterId;
    if (targetId == null) {
      final localizations = context.localizations();
      (next ? localizations.noNextChapter : localizations.noPreviousChapter)
          .toast();
      return;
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
  }

  Widget buildReaderContent(
    BuildContext context,
    ReaderScreenLoadedState state,
    int? prevChapterId,
    int? nextChapterId,
  ) {
    final bloc = context.read<ReaderScreenBloc>();
    final chapterDetail = state.chapterDetail;
    final paymentInfo = chapterDetail.paymentInfo;
    final loadingStatus = state.loadingStatus;
    final fontSize = state.fontSize;

    // 鸿蒙上出现过「请求成功但整页空白」的情况：内容元素为空时给出明确提示，
    // 而不是留一块白屏让人无法判断。
    final hasContent = chapterDetail.content.elements.isNotEmpty;
    if (loadingStatus.isLoading() && !hasContent) {
      return const Center(
        child: SizedBox(
          width: 40,
          height: 40,
          child: CircularProgressIndicator(),
        ),
      );
    }

    final paymentDetail =
        paymentInfo != null ? PaymentDetail(paymentInfo: paymentInfo) : null;

    final scrollReader = ChapterContentScroll(
      fontSize: fontSize,
      content: chapterDetail.content,
      padding: EdgeInsets.symmetric(
        horizontal: state.readerSettings.horizontalMargin +
            (isDesktop ? 100 : 0),
        vertical: state.readerSettings.verticalMargin + kToolbarHeight + 20,
      ),
      position: state.position,
      onPositionChange: (position) =>
          bloc.add(ReaderScreenPositionChanged(position: position)),
    );

    if (!hasContent) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            context.localizations().errorParse,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      );
    }

    final chapterId = chapterDetail.chapterId;
    final direction = state.readerSettings.direction;
    final Widget content;
    if (paymentDetail != null) {
      content = paymentDetail;
    } else if (direction.isHorizontal) {
      content = ChapterContentHorizontal(
        key: _keyForChapter(chapterId),
        openAtEnd: state.openAtEnd,
        fontSize: fontSize,
        content: chapterDetail.content,
        direction: direction,
        padding: EdgeInsets.symmetric(
          horizontal: state.readerSettings.horizontalMargin,
          vertical: state.readerSettings.verticalMargin,
        ),
        position: state.position,
        onPositionChange: (position) =>
            bloc.add(ReaderScreenPositionChanged(position: position)),
        onPageChanged: (current, total) {
          if (_pageIndex != current || _pageCount != total) {
            setState(() {
              _pageIndex = current;
              _pageCount = total;
            });
          }
        },
        onCenterTap: () => _toggleHud(context),
        onBoundary: (next) => _onBoundary(
          context,
          state,
          next,
          prevChapterId,
          nextChapterId,
        ),
      );
    } else {
      content = NotificationListener<OverscrollNotification>(
        onNotification: (notification) {
          final metrics = notification.metrics;
          if (notification.overscroll < 0 &&
              metrics.pixels <= metrics.minScrollExtent + 0.5) {
            _onBoundary(context, state, false, prevChapterId, nextChapterId);
          } else if (notification.overscroll > 0 &&
              metrics.pixels >= metrics.maxScrollExtent - 0.5) {
            _onBoundary(context, state, true, prevChapterId, nextChapterId);
          }
          return false;
        },
        child: scrollReader,
      );
    }

    final readerContent = content;
    // 当前章节的 key 在进度条回调里按 chapterId 取用。

    return isDesktop
        ? Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (event) => _toggleHud(context),
            child: readerContent,
          )
        : GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _toggleHud(context),
            child: readerContent,
          );
  }

  /// 底栏章节名点击后，列出本书全部章节供跳转。
  void _showChapterList(
    BuildContext context,
    ReaderScreenLoadedState state,
  ) {
    // 先取 bloc：Sheet 的 builder context 在 Provider 之上，取不到 ReaderScreenBloc。
    final bloc = context.read<ReaderScreenBloc>();
    final chapters = state.chapterDetail.volumes
        .expand((volume) => volume.chapters)
        .toList();
    final currentId = state.chapterDetail.chapterId;
    final currentIndex =
        chapters.indexWhere((chapter) => chapter.id == currentId).clamp(0, 1 << 30);
    final scrollController = ScrollController(
      initialScrollOffset: currentIndex > 0 ? currentIndex * 48.0 : 0,
    );
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * 0.6,
          child: ListView.builder(
            controller: scrollController,
            itemCount: chapters.length,
            itemBuilder: (itemContext, index) {
              final chapter = chapters[index];
              final isCurrent = chapter.id == currentId;
              return ListTile(
                dense: true,
                selected: isCurrent,
                title: Text(
                  chapter.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  if (isCurrent) {
                    return;
                  }
                  _lastReadChapterIdForPopResult = chapter.id;
                  bloc.add(
                    ReaderScreenChapterNavigated(
                      chapterId: chapter.id,
                      startAtBeginning: true,
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  void _toggleHud(BuildContext context) {
    context.read<ReaderScreenBloc>().add(ReaderScreenHudToggled());
  }

  void _backToPrevScreen(BuildContext context) {
    context.pop(_lastReadChapterIdForPopResult);
  }
}


/// 底栏上方的信息条：左右模式显示可拖动进度条，另外始终显示章节名。
class _ReaderFooterStrip extends StatelessWidget {
  final String chapterTitle;
  final VoidCallback onChapterListClicked;
  final int pageIndex;
  final int pageCount;
  final bool showProgress;
  final ValueChanged<int> onSeek;

  const _ReaderFooterStrip({
    required this.chapterTitle,
    required this.onChapterListClicked,
    required this.pageIndex,
    required this.pageCount,
    required this.showProgress,
    required this.onSeek,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final total = pageCount <= 1 ? 1 : pageCount;
    final maxValue = (total - 1).toDouble();
    final value = pageIndex.clamp(0, total - 1).toDouble();

    return Material(
      color: colorScheme.surface,
      elevation: 2,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showProgress)
              Row(
                children: [
                  Expanded(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _TicksPainter(
                              ticks: total.clamp(0, 60),
                              color: colorScheme.onSurface.withValues(
                                alpha: 0.25,
                              ),
                            ),
                          ),
                        ),
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 2,
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 12,
                            ),
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 5,
                            ),
                          ),
                          child: Slider(
                            value: value,
                            min: 0,
                            max: maxValue <= 0 ? 1 : maxValue,
                            divisions: maxValue <= 0 ? null : total - 1,
                            label: '${pageIndex + 1} / $pageCount',
                            onChanged: (v) => onSeek(v.round()),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${pageIndex + 1}/$pageCount',
                    style: theme.textTheme.labelSmall,
                  ),
                ],
              ),
            InkWell(
              onTap: onChapterListClicked,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              chapterTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.list_rounded, size: 16),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      showProgress ? '${pageIndex + 1}/$pageCount' : '',
                      style: theme.textTheme.labelSmall,
                    ),
                    const SizedBox(width: 6),
                    StreamBuilder<DateTime>(
                      stream: Stream<DateTime>.periodic(
                        const Duration(seconds: 30),
                        (_) => DateTime.now(),
                      ),
                      initialData: DateTime.now(),
                      builder: (context, snapshot) {
                        final now = snapshot.data ?? DateTime.now();
                        final text =
                            '${now.hour.toString().padLeft(2, '0')}:'
                            '${now.minute.toString().padLeft(2, '0')}';
                        return Text(text, style: theme.textTheme.labelSmall);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TicksPainter extends CustomPainter {
  final int ticks;
  final Color color;

  _TicksPainter({required this.ticks, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (ticks <= 1) {
      return;
    }
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    final y = size.height / 2;
    for (var i = 0; i < ticks; i++) {
      final x = size.width * i / (ticks - 1);
      canvas.drawLine(Offset(x, y - 4), Offset(x, y + 4), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TicksPainter oldDelegate) {
    return oldDelegate.ticks != ticks || oldDelegate.color != color;
  }
}


/// 阅读区底部信息：左侧章节名，右侧页码与系统时间。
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

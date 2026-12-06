import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/screen/reader/reader_screen_bloc.dart';
import 'package:masiro/bloc/screen/reader/reader_screen_event.dart';
import 'package:masiro/bloc/screen/reader/reader_screen_state.dart';
import 'package:masiro/misc/chapter.dart';
import 'package:masiro/misc/context.dart';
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
                    return ErrorMessage(failure: state.failure);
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
        AnimatedSwitcher(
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
        TopBar(
          title: chapterDetail.title,
          isVisible: isHudVisible,
          onNavigateBack: () => _backToPrevScreen(context),
        ),
        BottomBar(
          isVisible: isHudVisible,
          prevChapterId: prevChapter?.id,
          nextChapterId: nextChapter?.id,
          onNavigateTo: (chapterId) {
            _lastReadChapterIdForPopResult = chapterId;
            bloc.add(ReaderScreenChapterNavigated(chapterId: chapterId));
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
        if (state.readerSettings.direction.isHorizontal && isHudVisible)
          Positioned(
            left: 16,
            right: 16,
            bottom: bottomBarHeight + MediaQuery.of(context).padding.bottom + 6,
            child: _ChapterProgress(
              current: _pageIndex,
              total: _pageCount,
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
      padding: isDesktop
          ? const EdgeInsets.symmetric(
              horizontal: 120,
              vertical: kToolbarHeight * 2,
            )
          : const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: kToolbarHeight * 2,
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

    final direction = state.readerSettings.direction;
    final Widget content;
    if (paymentDetail != null) {
      content = paymentDetail;
    } else if (direction.isHorizontal) {
      content = ChapterContentHorizontal(
        fontSize: fontSize,
        content: chapterDetail.content,
        direction: direction,
        padding: isDesktop
            ? const EdgeInsets.symmetric(horizontal: 120, vertical: 24)
            : const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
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

  void _toggleHud(BuildContext context) {
    context.read<ReaderScreenBloc>().add(ReaderScreenHudToggled());
  }

  void _backToPrevScreen(BuildContext context) {
    context.pop(_lastReadChapterIdForPopResult);
  }
}


/// 左右翻页模式的章节进度条：按页数画刻度，当前页高亮。
class _ChapterProgress extends StatelessWidget {
  final int current;
  final int total;

  const _ChapterProgress({required this.current, required this.total});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ratio = total <= 1 ? 0.0 : current / (total - 1);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 18,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return CustomPaint(
                size: Size(constraints.maxWidth, 18),
                painter: _ProgressPainter(
                  ratio: ratio,
                  ticks: total.clamp(0, 60),
                  color: theme.colorScheme.primary,
                  track: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 2),
        Text(
          total == 0 ? '' : '${current + 1} / $total',
          style: theme.textTheme.labelSmall,
        ),
      ],
    );
  }
}

class _ProgressPainter extends CustomPainter {
  final double ratio;
  final int ticks;
  final Color color;
  final Color track;

  _ProgressPainter({
    required this.ratio,
    required this.ticks,
    required this.color,
    required this.track,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final trackPaint = Paint()
      ..color = track
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, y), Offset(size.width, y), trackPaint);

    final fillPaint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    if (ratio > 0) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width * ratio.clamp(0.0, 1.0), y),
        fillPaint,
      );
    }

    final tickPaint = Paint()
      ..color = track
      ..strokeWidth = 1;
    if (ticks > 1) {
      for (var i = 0; i < ticks; i++) {
        final x = size.width * i / (ticks - 1);
        canvas.drawLine(Offset(x, y - 5), Offset(x, y + 5), tickPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ProgressPainter oldDelegate) {
    return oldDelegate.ratio != ratio ||
        oldDelegate.ticks != ticks ||
        oldDelegate.color != color;
  }
}

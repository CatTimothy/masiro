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
        buildReaderContent(context, state, prevChapter?.id, nextChapter?.id),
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
    context.read<ReaderScreenBloc>().add(
          ReaderScreenChapterNavigated(chapterId: targetId),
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

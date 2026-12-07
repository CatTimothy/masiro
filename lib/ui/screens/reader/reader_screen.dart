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
  final Map<int, GlobalKey<ChapterContentScrollState>> _scrollKeys = {};

  /// 上下滚动模式的章节进度（0~1）。
  double _verticalProgress = 0;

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 明确底色，避免任何“透出下层”的视觉。
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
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
        // 收起状态下的底部信息：实色背景，避免与正文重叠。
        if (!isHudVisible)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              color: Theme.of(context).colorScheme.surface,
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 6,
                bottom: MediaQuery.of(context).padding.bottom + 6,
              ),
              child: _BottomInfoRow(
                chapterTitle: chapterDetail.title,
                current: _pageIndex,
                total: _pageCount,
                showPageNumbers: state.readerSettings.direction.isHorizontal,
              ),
            ),
          ),
        TopBar(
          title: chapterDetail.title,
          isVisible: isHudVisible,
          onNavigateBack: () => _backToPrevScreen(context),
        ),
        // 上下滚动模式：屏幕右侧中部显示章节进度条。
        if (!state.readerSettings.direction.isHorizontal)
          Positioned(
            right: 0,
            top: MediaQuery.sizeOf(context).height * 0.25,
            bottom: MediaQuery.sizeOf(context).height * 0.25,
            child: _VerticalScrubber(
              progress: _verticalProgress,
              onSeek: (value) {
                setState(() => _verticalProgress = value);
                _scrollKeyFor(chapterId).currentState?.seekToRatio(value);
              },
            ),
          ),
        BottomBar(
          isVisible: isHudVisible,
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
          chapterTitle: chapterDetail.title,
          pageIndex: _pageIndex,
          pageCount: _pageCount,
          showProgress: state.readerSettings.direction.isHorizontal,
          onSeek: (page) =>
              _keyForChapter(chapterId).currentState?.seekToPage(page),
          onChapterListClicked: () => _showChapterList(context, state),
        ),
      ],
    );
  }
}

/// 上下滚动模式的竖向进度条：带刻度、可拖动。
class _VerticalScrubber extends StatelessWidget {
  final double progress;
  final ValueChanged<double> onSeek;

  const _VerticalScrubber({required this.progress, required this.onSeek});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 36,
      child: RotatedBox(
        quarterTurns: 3,
        child: SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 2,
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
          ),
          child: Slider(
            value: progress.clamp(0.0, 1.0),
            label: '${(progress * 100).round()}%',
            onChanged: onSeek,
          ),
        ),
      ),
    );
  }
}

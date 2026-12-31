import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/screen/comments/comments_screen_bloc.dart';
import 'package:masiro/bloc/screen/comments/comments_screen_state.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/comment.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/screens/comments/comment_card.dart';
import 'package:masiro/ui/screens/comments/comment_composer.dart';
import 'package:masiro/ui/screens/comments/pagination_dialog.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

/// 章末评论区。
///
/// 上下模式接在正文后面（[scrollable] 为 false），左右模式单独占一页、
/// 在页内滚动。右上角可以关闭，之后在阅读设置里重新打开。
class ChapterEndComments extends StatefulWidget {
  const ChapterEndComments({
    super.key,
    required this.bloc,
    required this.chapterId,
    required this.onTap,
    required this.onClose,
    this.scrollable = false,
  });

  /// 由阅读页持有：翻走再翻回来不用重新载入。
  final CommentsScreenBloc bloc;
  final int chapterId;

  /// 点空白处：呼出或收起顶栏、底栏。
  final VoidCallback onTap;
  final VoidCallback onClose;
  final bool scrollable;

  /// 落在评论区里的指针。阅读页据此不把它当成翻页或呼出顶栏的点击。
  static bool ownsPointer(int pointer) => _pointer == pointer;
  static int? _pointer;

  @override
  State<ChapterEndComments> createState() => _ChapterEndCommentsState();
}

class _ChapterEndCommentsState extends State<ChapterEndComments> {
  final _scrollController = ScrollController();
  final _headerKey = GlobalKey();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_loadMyUserId());
    if (widget.bloc.state.pagedComments.isEmpty) {
      unawaited(_run(widget.bloc.loadPrevPage));
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// 选一页直接跳过去，并回到评论区开头。
  Future<void> _selectPage(CommentsScreenState state) async {
    final page = await showDialog<int>(
      context: context,
      builder: (_) => PaginationDialog(
        totalPages: state.totalPages,
        currentPage: state.page,
      ),
    );
    if (page == null || !mounted) {
      return;
    }
    await _run(() => widget.bloc.jumpToPage(page));
    if (!mounted || _error != null) {
      return;
    }
    // 等这一页的评论排好再滚。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      } else if (_headerKey.currentContext case final header?) {
        // 留出顶栏的位置，标题不会被盖住。
        unawaited(Scrollable.ensureVisible(header, alignment: 0.2));
      }
    });
  }

  /// 自己的评论才显示「删除」。
  Future<void> _loadMyUserId() async {
    try {
      await getIt<MasiroRepository>()
          .ensureMyUserId(chapterId: widget.chapterId);
    } catch (error) {
      getIt<Logger>().w('章末评论读取当前账号失败: $error');
      return;
    }
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _run(Future<void> Function() load) async {
    if (_busy) {
      return;
    }
    _busy = true;
    _error = null;
    if (mounted) {
      setState(() {});
    }
    try {
      await load();
    } catch (error) {
      if (mounted) {
        _error = toFailure(error).localizedMessage(context.localizations());
      }
    } finally {
      _busy = false;
      if (mounted) {
        setState(() {});
      }
    }
  }

  bool _hasMore(CommentsScreenState state) {
    final last = state.pagedComments.lastOrNull;
    return last != null && last.page < state.totalPages;
  }

  Future<void> _compose() async {
    final posted = await showCommentComposer(
      context,
      chapterId: widget.chapterId,
      novelId: null,
    );
    if (posted && mounted) {
      await _run(widget.bloc.reloadLastPage);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (event) => ChapterEndComments._pointer = event.pointer,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // 空白处的点击留在评论区，不翻页。
        onTap: widget.onTap,
        // 正文的文字选取不延伸到评论；评论自己可以选字。
        child: SelectionContainer.disabled(
          child: BlocBuilder<CommentsScreenBloc, CommentsScreenState>(
            bloc: widget.bloc,
            builder: _buildContent,
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, CommentsScreenState state) {
    final comments = state.comments;
    final header = _buildHeader(context, state);
    if (!widget.scrollable) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          for (final comment in comments) _buildCard(state, comment),
          _buildFooter(context, state),
        ],
      );
    }
    return Column(
      children: [
        header,
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification.metrics.axis == Axis.vertical &&
                  notification.metrics.extentAfter < 400 &&
                  _error == null &&
                  _hasMore(state)) {
                unawaited(_run(widget.bloc.loadNextPage));
              }
              // 不往外传：外层靠滚动通知判断翻页和切章。
              return true;
            },
            child: ListView.builder(
              controller: _scrollController,
              padding: EdgeInsets.zero,
              itemCount: comments.length + 1,
              itemBuilder: (context, index) => index < comments.length
                  ? _buildCard(state, comments[index])
                  : _buildFooter(context, state),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context, CommentsScreenState state) {
    final localizations = context.localizations();
    return Row(
      key: _headerKey,
      children: [
        // 点标题进完整的评论页。
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => unawaited(
                context.push(
                  RoutePath.comments,
                  extra: {'chapterId': widget.chapterId},
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        state.pagedComments.isEmpty
                            ? localizations.chapterComments
                            : '${localizations.chapterComments} '
                                '(${state.totalCount})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (state.totalPages > 1)
          IconButton(
            tooltip: localizations.jumpTo,
            onPressed: _busy ? null : () => unawaited(_selectPage(state)),
            icon: const Icon(Icons.receipt_long_rounded),
          ),
        IconButton(
          tooltip: localizations.comment,
          onPressed: _compose,
          icon: const Icon(Icons.add_comment_outlined),
        ),
        IconButton(
          tooltip: localizations.close,
          onPressed: widget.onClose,
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    );
  }

  Widget _buildCard(CommentsScreenState state, Comment comment) {
    final page = state.pagedComments
            .where((paged) => paged.data.contains(comment))
            .firstOrNull
            ?.page ??
        state.page;
    return CommentCard(
      key: ValueKey<int>(comment.id),
      comment: comment,
      page: page,
      onPosted: () => unawaited(_run(() => widget.bloc.jumpToPage(page))),
    );
  }

  Widget _buildFooter(BuildContext context, CommentsScreenState state) {
    final localizations = context.localizations();
    final Widget child;
    if (_error case final error?) {
      child = Column(
        children: [
          Text(error, textAlign: TextAlign.center),
          TextButton(
            onPressed: () => unawaited(
              _run(
                state.pagedComments.isEmpty
                    ? widget.bloc.loadPrevPage
                    : widget.bloc.loadNextPage,
              ),
            ),
            child: Text(localizations.retry),
          ),
        ],
      );
    } else if (_busy || state.pagedComments.isEmpty) {
      child = const AppLoadingIndicator();
    } else if (_hasMore(state)) {
      child = TextButton(
        onPressed: () => unawaited(_run(widget.bloc.loadNextPage)),
        child: Text(localizations.readerMoreComments),
      );
    } else if (state.comments.isEmpty) {
      child = Text(localizations.forumNoComments);
    } else {
      return const SizedBox(height: 16);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(child: child),
    );
  }
}

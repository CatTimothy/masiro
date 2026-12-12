import 'dart:async';

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/screen/comments/comments_screen_bloc.dart';
import 'package:masiro/bloc/screen/comments/comments_screen_state.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/ui/screens/comments/comment_card.dart';
import 'package:masiro/ui/screens/comments/comment_composer.dart';
import 'package:masiro/ui/screens/comments/pagination_dialog.dart';
import 'package:masiro/ui/widgets/message.dart';

class CommentsScreen extends StatefulWidget {
  final int? novelId;
  final int? chapterId;

  const CommentsScreen({
    super.key,
    this.novelId,
    this.chapterId,
  });

  @override
  State<CommentsScreen> createState() => _CommentsScreenState();
}

class _CommentsScreenState extends State<CommentsScreen> {
  late final ScrollController _scrollController;
  late final EasyRefreshController _easyRefreshController;

  int? _targetPage;

  /// 评论编辑弹窗打开期间，把评论页移出布局：
  /// 键盘 insets 变化时就不会把整页富文本评论重新布局一遍。
  var _modalOpen = false;

  /// Bloc 引用：楼层跳转直接调它，不再依赖「刷新回调」间接传参。
  CommentsScreenBloc? _bloc;

  @override
  void initState() {
    super.initState();
    _loadMyUserId();
    _scrollController = ScrollController();
    if (isDesktop) {
      _scrollController.addListener(_onScroll);
    }
    _easyRefreshController = EasyRefreshController();
  }

  @override
  void dispose() {
    if (isDesktop) {
      _scrollController.removeListener(_onScroll);
    }
    _scrollController.dispose();
    _easyRefreshController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sw = Stopwatch()..start();
    final localizations = context.localizations();

    final novelId = widget.novelId;
    final chapterId = widget.chapterId;

    final title = novelId != null
        ? localizations.novelComments
        : localizations.chapterComments;

    return BlocProvider(
      create: (_) => CommentsScreenBloc(
        novelId: novelId,
        chapterId: chapterId,
      ),
      child: BlocBuilder<CommentsScreenBloc, CommentsScreenState>(
        builder: (context, state) {
          final inner = Stopwatch()..start();
          final scaffold = Offstage(
            offstage: _modalOpen,
            child: Scaffold(
            appBar: AppBar(
              leading: IconButton(
                onPressed: () => context.pop(),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              title: Text(title),
              actions: [
                IconButton(
                  tooltip: localizations.comment,
                  onPressed: () => _postComment(context),
                  icon: const Icon(Icons.add_comment_rounded),
                ),
                IconButton(
                  onPressed: () => _selectPage(state),
                  icon: const Icon(Icons.receipt_long_rounded),
                ),
              ],
            ),
            // 横屏时评论内容避让左右安全区（刘海/手势区）
            body: SafeArea(
              top: false,
              bottom: false,
              child: buildEasyRefresh(context, state),
            ),
          ),
          );
          if (getIt.isRegistered<Logger>()) {
            getIt<Logger>().i(
              'comments-build: outer=${sw.elapsedMilliseconds - inner.elapsedMilliseconds}ms '
              'inner=${inner.elapsedMilliseconds}ms comments=${state.comments.length}',
            );
          }
          return scaffold;
        },
      ),
    );
  }

  Widget buildEasyRefresh(
    BuildContext context,
    CommentsScreenState state,
  ) {
    final localizations = context.localizations();
    final bloc = context.read<CommentsScreenBloc>();
    _bloc = bloc;
    final comments = state.comments;

    return EasyRefresh(
      refreshOnStart: true,
      controller: _easyRefreshController,
      header: classicHeader(context),
      footer: classicFooter(context),
      onRefresh: () async {
        if (_targetPage != null) {
          await bloc.jumpToPage(_targetPage!);
          _targetPage = null;
          return IndicatorResult.success;
        }
        final hasMore = await bloc.loadPrevPage();
        return hasMore ? IndicatorResult.success : IndicatorResult.noMore;
      },
      onLoad: () async {
        final hasMore = await bloc.loadNextPage();
        return hasMore ? IndicatorResult.success : IndicatorResult.noMore;
      },
      child: comments.isNotEmpty
          ? ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              // 固定缓存范围：避免键盘动画时把整列评论都重新布局。
              cacheExtent: 600,
              itemCount: comments.length,
              itemBuilder: (context, index) {
                final comment = comments[index];
                // 每条评论独立一层：单条重排不会带着整列一起重绘。
                return RepaintBoundary(
                  child: CommentCard(
                    comment: comment,
                    page: state.page,
                    onPosted: () => bloc.jumpToPage(state.page),
                  ),
                );
              },
            )
          : LayoutBuilder(
              builder: (context, constraints) => ListView(
                children: [
                  Container(
                    padding: const EdgeInsets.all(20.0),
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Message(message: localizations.noContentMessage),
                  ),
                ],
              ),
            ),
    );
  }

  void _onScroll() {
    if (!_isBottom) {
      return;
    }
    final mode = _easyRefreshController.footerState?.mode;
    if (mode != IndicatorMode.ready && mode != IndicatorMode.inactive) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _easyRefreshController.callLoad();
    });
  }

  /// 拉一次当前账号 uid，决定「删除评论」按钮是否显示。
  Future<void> _loadMyUserId() async {
    await getIt<MasiroRepository>().ensureMyUserId(
      chapterId: widget.chapterId,
      novelId: widget.novelId,
    );
    if (mounted) {
      setState(() {});
    }
  }

  bool get _isBottom {
    if (!_scrollController.hasClients) return false;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final currentScroll = _scrollController.offset;
    return currentScroll >= (maxScroll - 5.0);
  }

  /// 发表新评论（顶层，parent/top 都是 0）。
  Future<void> _postComment(BuildContext blocContext) async {
    setState(() => _modalOpen = true);
    final posted = await showCommentComposer(
      context,
      chapterId: widget.chapterId,
      novelId: widget.novelId,
    );
    if (mounted) {
      setState(() => _modalOpen = false);
    }
    if (!posted || !blocContext.mounted) {
      return;
    }
    await blocContext.read<CommentsScreenBloc>().reloadLastPage();
  }

  void _selectPage(CommentsScreenState state) {
    final currentPage = state.page;
    final totalPages = state.totalPages;

    showDialog(
      context: context,
      builder: (context) {
        return PaginationDialog(
          totalPages: totalPages,
          currentPage: currentPage,
          onPageChanged: (int page) {
            // 之前是设置 _targetPage 再触发下拉刷新去消费它：
            // 只要刷新控制器不在 idle（比如刚手动下拉过），callRefresh 就会被忽略，
            // 于是「刷新后再跳楼层」永远不生效。这里直接调用 bloc。
            _targetPage = null;
            context.pop();
            final bloc = _bloc;
            if (bloc != null) {
              unawaited(bloc.jumpToPage(page));
            }
          },
        );
      },
    );
  }
}

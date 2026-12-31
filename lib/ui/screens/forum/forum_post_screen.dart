import 'dart:async';

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/network/forum_parser.dart';
import 'package:masiro/data/repository/history_repository.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/comment.dart';
import 'package:masiro/data/repository/model/paged_data.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/desktop_shortcut.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/html_linkify.dart';
import 'package:masiro/misc/masiro_content_link.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/share.dart';
import 'package:masiro/misc/time_ago.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/screens/comments/comment_card.dart';
import 'package:masiro/ui/screens/comments/comment_composer.dart';
import 'package:masiro/ui/screens/comments/pagination_dialog.dart';
import 'package:masiro/ui/screens/forum/forum_giveaway_card.dart';
import 'package:masiro/ui/screens/forum/forum_post_paywall_view.dart';
import 'package:masiro/ui/screens/forum/forum_rate_dialog.dart';
import 'package:masiro/ui/screens/forum/forum_widgets.dart';
import 'package:masiro/ui/screens/reader/reward_dialog.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
import 'package:masiro/ui/widgets/share_icon_button.dart';

/// 原生帖子详情：主楼 + 只看楼主 + 评论区。
class ForumPostScreen extends StatefulWidget {
  const ForumPostScreen({super.key, required this.postId});

  final int postId;

  @override
  State<ForumPostScreen> createState() => _ForumPostScreenState();
}

class _ForumPostScreenState extends State<ForumPostScreen> {
  late final MasiroRepository _repository;
  late final EasyRefreshController _refreshController;
  ForumPostDetail? _post;
  ForumPostPaywall? _paywall;
  String? _error;
  bool _loading = true;
  bool _historyRecorded = false;

  /// 已载入的评论和它所在的页；滚动到底时接着载入下一页。
  List<({Comment comment, int page})> _comments = const [];

  /// 已载入的最后一页。
  int _commentPage = 1;
  int _commentTotalPages = 1;
  int _commentTotal = 0;
  bool _commentsLoading = false;
  bool _onlyAuthor = false;
  String? _commentsError;
  bool _moreLoading = false;
  bool _moreFailed = false;

  /// 每次重新载入评论加一；旧请求晚到时据此丢弃。
  int _commentsToken = 0;
  int? _accountId;
  bool _postActionBusy = false;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _repository = getIt<MasiroRepository>();
    _refreshController = EasyRefreshController();
    unawaited(_load());
  }

  @override
  void dispose() {
    _refreshController.dispose();
    super.dispose();
  }

  Future<void> _load({bool showLoading = true}) async {
    if (showLoading) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final access = await _repository.getForumPostAccess(widget.postId);
      final accountId =
          (await getIt<UserRepository>().getCurrentUser())?.userId;
      if (!mounted) {
        return;
      }
      final paywall = access.paywall;
      if (paywall != null) {
        setState(() {
          _accountId = accountId;
          _paywall = paywall;
          _post = null;
          _comments = const [];
          _loading = false;
          _error = null;
        });
        return;
      }
      final post = access.detail!;
      final prefs = PreferencesRepository();
      final localLiked =
          accountId == null ? null : prefs.forumPostLiked(accountId, post.id);
      final localCount = accountId == null
          ? null
          : prefs.forumPostLikeCount(accountId, post.id);
      final normalized = post.copyWith(
        liked: localLiked ?? post.liked,
        likeCount: localCount ?? post.likeCount,
      );
      setState(() {
        _accountId = accountId;
        _paywall = null;
        _post = normalized;
        _loading = false;
        _error = null;
      });
      _recordHistory(normalized);
      await _loadComments(page: 1);
    } catch (error) {
      if (!mounted) {
        return;
      }
      final message =
          toFailure(error).localizedMessage(context.localizations());
      if (_post != null) {
        setState(() {
          _loading = false;
          _error = null;
        });
        message.toast();
        return;
      }
      setState(() {
        _loading = false;
        _error = message;
      });
    }
  }

  Future<PagedData<Comment>> _fetchComments(int page) =>
      _repository.getPostComments(
        postId: widget.postId,
        page: page,
        onlyAuthor: _onlyAuthor,
      );

  void _applyTotals(PagedData<Comment> data) {
    _commentTotalPages = data.totalPages < 1 ? 1 : data.totalPages;
    _commentTotal = data.totalCount;
  }

  /// 从 [page] 重新开始显示评论，往下滚动会接着载入后面的页。
  Future<void> _loadComments({required int page}) async {
    if (_post == null) {
      return;
    }
    final token = ++_commentsToken;
    setState(() {
      _commentPage = page;
      _commentsLoading = true;
      _commentsError = null;
      _moreLoading = false;
      _moreFailed = false;
      _comments = const [];
    });
    try {
      final data = await _fetchComments(page);
      if (!mounted || token != _commentsToken) {
        return;
      }
      setState(() {
        _comments = [
          for (final comment in data.data) (comment: comment, page: page),
        ];
        _applyTotals(data);
        _commentsLoading = false;
      });
    } catch (error) {
      if (!mounted || token != _commentsToken) {
        return;
      }
      setState(() {
        _commentsLoading = false;
        _commentsError =
            toFailure(error).localizedMessage(context.localizations());
      });
    }
  }

  Future<void> _loadMoreComments() async {
    if (_post == null ||
        _commentsLoading ||
        _moreLoading ||
        _commentsError != null ||
        _commentPage >= _commentTotalPages) {
      return;
    }
    final token = _commentsToken;
    final page = _commentPage + 1;
    setState(() {
      _moreLoading = true;
      _moreFailed = false;
    });
    try {
      final data = await _fetchComments(page);
      if (!mounted || token != _commentsToken) {
        return;
      }
      // 载入期间有新评论时，同一条可能同时出现在两页。
      final known = {for (final item in _comments) item.comment.id};
      setState(() {
        _comments = [
          ..._comments,
          for (final comment in data.data)
            if (known.add(comment.id)) (comment: comment, page: page),
        ];
        _commentPage = page;
        _applyTotals(data);
        _moreLoading = false;
      });
    } catch (error) {
      if (!mounted || token != _commentsToken) {
        return;
      }
      setState(() {
        _moreLoading = false;
        _moreFailed = true;
      });
    }
  }

  /// 回复或删除后只更新那一页，不打断阅读位置。
  Future<void> _refreshCommentPage(int page) async {
    final token = _commentsToken;
    try {
      final data = await _fetchComments(page);
      if (!mounted || token != _commentsToken) {
        return;
      }
      final others = {
        for (final item in _comments)
          if (item.page != page) item.comment.id,
      };
      setState(() {
        _comments = [
          for (final item in _comments)
            if (item.page < page) item,
          for (final comment in data.data)
            if (!others.contains(comment.id)) (comment: comment, page: page),
          for (final item in _comments)
            if (item.page > page) item,
        ];
        _applyTotals(data);
      });
    } catch (error) {
      if (mounted) {
        toFailure(error).localizedMessage(context.localizations()).toast();
      }
    }
  }

  /// 新评论在最后一页；发表后跳过去。
  Future<void> _showNewestComments() async {
    await _loadComments(page: _commentTotalPages);
    if (mounted && _commentPage < _commentTotalPages) {
      await _loadComments(page: _commentTotalPages);
    }
  }

  bool _onScroll(Notification notification) {
    final metrics = switch (notification) {
      final ScrollNotification n when n.depth == 0 => n.metrics,
      final ScrollMetricsNotification n when n.depth == 0 => n.metrics,
      _ => null,
    };
    // 载入失败后不自动重试，等用户点「重试」。
    if (metrics != null && metrics.extentAfter < 600) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_moreFailed) {
          unawaited(_loadMoreComments());
        }
      });
    }
    return false;
  }

  void _recordHistory(ForumPostDetail post) {
    if (_historyRecorded) {
      return;
    }
    _historyRecorded = true;
    unawaited(() async {
      try {
        final user = await getIt<UserRepository>().getCurrentUser();
        await HistoryRepository().recordPostOpen(
          userId: user?.userId ?? defaultUserId,
          forumId: post.forumId,
          postId: post.id,
          title: post.title,
        );
      } catch (error) {
        if (getIt.isRegistered<Logger>()) {
          getIt<Logger>().w('record post open history failed: $error');
        }
      }
    }());
  }

  Future<void> _toggleLike() async {
    final post = _post;
    if (post == null) {
      return;
    }
    final liked = !post.liked;
    final result = await _repository.setPostLike(
      postId: post.id,
      liked: liked,
      csrfToken: post.csrfToken,
    );
    if (!mounted) {
      return;
    }
    if (result.ok || result.alreadyDone) {
      final count = result.num ??
          (result.alreadyDone
              ? post.likeCount
              : (liked
                  ? post.likeCount + 1
                  : (post.likeCount > 0 ? post.likeCount - 1 : 0)));
      setState(() {
        _post = post.copyWith(likeCount: count, liked: liked);
      });
      final accountId = _accountId;
      if (accountId != null) {
        await PreferencesRepository().setForumPostLike(
          accountId,
          post.id,
          liked: liked,
          count: count,
        );
      }
      return;
    }
    if (result.msg != null) {
      result.msg!.toast();
    }
  }

  Future<void> _toggleCollect() async {
    final post = _post;
    if (post == null) {
      return;
    }
    final collected = !post.collected;
    final result = await _repository.setPostCollected(
      postId: post.id,
      collected: collected,
    );
    if (!mounted) {
      return;
    }
    if (result.ok) {
      setState(() => _post = post.copyWith(collected: collected));
      result.msg?.toast();
      return;
    }
    (result.msg ?? context.localizations().operationFailed).toast();
  }

  Future<void> _ratePost() async {
    final post = _post;
    if (post == null) {
      return;
    }
    final draft = await showDialog<ForumRatingDraft>(
      context: context,
      builder: (_) => const ForumRateDialog(),
    );
    if (draft == null || !mounted) {
      return;
    }
    final result = await _repository.ratePost(
      postId: post.id,
      point: draft.point,
      memo: draft.memo,
      sendNotice: draft.sendNotice,
      csrfToken: post.csrfToken,
    );
    if (!mounted) {
      return;
    }
    if (result.ok) {
      context.localizations().ratingSuccess.toast();
      return;
    }
    (result.msg ?? context.localizations().ratingFailed).toast();
  }

  Future<void> _rewardPost() async {
    final post = _post;
    if (post == null || post.userId <= 0) {
      return;
    }
    final cost = await showDialog<int>(
      context: context,
      builder: (_) => const RewardDialog(),
    );
    if (cost == null || cost <= 0 || !mounted) {
      return;
    }
    final result = await _repository.payUser(
      userId: post.userId,
      cost: cost,
      csrfToken: post.csrfToken,
    );
    if (!mounted) {
      return;
    }
    if (result.ok) {
      (result.msg ?? context.localizations().rewardSuccess).toast();
      return;
    }
    (result.msg ?? context.localizations().rewardFailed).toast();
  }

  void _onPostMenu(String action) {
    switch (action) {
      case 'like':
        unawaited(_toggleLike());
      case 'rate':
        unawaited(_ratePost());
      case 'reward':
        unawaited(_rewardPost());
      case 'share':
        unawaited(_share());
      case 'collect':
        unawaited(_toggleCollect());
    }
  }

  bool _isOwnPost(ForumPostDetail post) =>
      _accountId != null && post.userId == _accountId;

  /// 编辑只给自己的帖子；删除另外还看站点页面上有没有删除入口。
  bool _canEdit(ForumPostDetail post) => post.canManage && _isOwnPost(post);

  bool _canDelete(ForumPostDetail post) => post.canDelete || _canEdit(post);

  Widget _buildPostMenu(ForumPostDetail post, AppLocalizations localizations) {
    return PopupMenuButton<String>(
      tooltip: localizations.like,
      icon: const Icon(Icons.thumb_up_alt_outlined),
      onSelected: _onPostMenu,
      itemBuilder: (context) => [
        PopupMenuItem(
          value: 'like',
          child: _menuRow(
            post.liked
                ? Icons.thumb_up_alt_rounded
                : Icons.thumb_up_alt_outlined,
            post.liked ? localizations.unlike : localizations.like,
          ),
        ),
        if (post.canRate)
          PopupMenuItem(
            value: 'rate',
            child: _menuRow(Icons.star_outline_rounded, localizations.rating),
          ),
        if (post.userId > 0 && !_isOwnPost(post))
          PopupMenuItem(
            value: 'reward',
            child:
                _menuRow(Icons.favorite_border_rounded, localizations.reward),
          ),
        PopupMenuItem(
          value: 'share',
          child: _menuRow(Icons.share_rounded, localizations.share),
        ),
        PopupMenuItem(
          value: 'collect',
          child: _menuRow(
            post.collected
                ? Icons.bookmark_rounded
                : Icons.bookmark_border_rounded,
            post.collected ? localizations.uncollect : localizations.collect,
          ),
        ),
      ],
    );
  }

  Widget _menuRow(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 10),
        Text(label),
      ],
    );
  }

  Future<void> _toggleOnlyAuthor() async {
    setState(() => _onlyAuthor = !_onlyAuthor);
    await _loadComments(page: 1);
  }

  Future<void> _openPostEditor() async {
    final post = _post;
    if (post == null) {
      return;
    }
    final changed = await context.push<bool>(
      RoutePath.forumPostEditor,
      extra: {
        'forumId': post.forumId,
        'postId': post.id,
        'initialTitle': post.title,
        'initialContent': post.contentHtml,
        'csrfToken': post.csrfToken,
      },
    );
    if ((changed ?? false) && mounted) {
      _changed = true;
      await _load(showLoading: false);
    }
  }

  Future<void> _applyPostAction(
    Future<({bool ok, String? msg})> Function() action,
  ) async {
    if (_postActionBusy) {
      return;
    }
    _postActionBusy = true;
    try {
      final result = await action();
      if (!mounted) {
        return;
      }
      final localizations = context.localizations();
      if (result.ok) {
        _changed = true;
        localizations.saved.toast();
        await _load(showLoading: false);
      } else {
        final msg = result.msg;
        (msg == null || msg.isEmpty || msg.contains('Exception'))
            ? localizations.operationFailed.toast()
            : msg.toast();
      }
    } finally {
      _postActionBusy = false;
    }
  }

  Future<int?> _promptPostNumber({
    required String label,
    required int min,
    required int max,
  }) async {
    final localizations = context.localizations();
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(label),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(localizations.cancel),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: Text(localizations.confirm),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null) {
      return null;
    }
    final number = int.tryParse(value);
    if (number == null || number < min || number > max) {
      localizations.operationFailed.toast();
      return null;
    }
    return number;
  }

  Future<void> _editPostLevel() async {
    final post = _post;
    if (post == null) {
      return;
    }
    final localizations = context.localizations();
    final level = await _promptPostNumber(
      label: localizations.forumPostLevelPrompt,
      min: 1,
      max: 9,
    );
    if (level == null || !mounted) {
      return;
    }
    await _applyPostAction(
      () => _repository.setForumPostLevelLimit(
        postId: post.id,
        level: level,
      ),
    );
  }

  Future<void> _unlimitPostLevel() async {
    final post = _post;
    if (post == null) {
      return;
    }
    await _applyPostAction(
      () => _repository.unlimitForumPostLevel(postId: post.id),
    );
  }

  Future<void> _editPostCost() async {
    final post = _post;
    if (post == null) {
      return;
    }
    final localizations = context.localizations();
    final cost = await _promptPostNumber(
      label: localizations.forumPostCostPrompt,
      min: 1,
      max: 9999999999,
    );
    if (cost == null || !mounted) {
      return;
    }
    await _applyPostAction(
      () => _repository.setForumPostCost(postId: post.id, cost: cost),
    );
  }

  Future<void> _unlimitPostCost() async {
    final post = _post;
    if (post == null) {
      return;
    }
    await _applyPostAction(
      () => _repository.unlimitForumPostCost(postId: post.id),
    );
  }

  Future<void> _deletePost() async {
    final post = _post;
    if (post == null) {
      return;
    }
    final localizations = context.localizations();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(localizations.forumPostDelete),
        content: Text(localizations.forumPostDeleteConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(localizations.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(localizations.confirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final result = await _repository.deleteForumPost(postId: post.id);
    if (!mounted) {
      return;
    }
    if (result.ok) {
      localizations.forumPostDeleteSuccess.toast();
      context.pop(true);
    } else {
      (result.msg ?? localizations.operationFailed).toast();
    }
  }

  void _onOwnerMenu(String action) {
    final post = _post;
    if (post == null) {
      return;
    }
    switch (action) {
      case 'edit':
        unawaited(_openPostEditor());
      case 'notice':
        unawaited(
          _applyPostAction(
            () => _repository.setForumPostNotice(
              postId: post.id,
              closed: !post.noticeClosed,
            ),
          ),
        );
      case 'level':
        unawaited(_editPostLevel());
      case 'unlimitLevel':
        unawaited(_unlimitPostLevel());
      case 'cost':
        unawaited(_editPostCost());
      case 'unlimitCost':
        unawaited(_unlimitPostCost());
      case 'delete':
        unawaited(_deletePost());
    }
  }

  Widget _buildOwnerMenu(
    ForumPostDetail post,
    AppLocalizations localizations,
  ) {
    return PopupMenuButton<String>(
      tooltip: localizations.forumPostSettings,
      icon: const Icon(Icons.tune_rounded),
      onSelected: _onOwnerMenu,
      itemBuilder: (context) => [
        if (_canEdit(post))
          PopupMenuItem(
            value: 'edit',
            child: _menuRow(Icons.edit_rounded, localizations.forumPostEdit),
          ),
        if (post.canSetNotice)
          PopupMenuItem(
            value: 'notice',
            child: _menuRow(
              post.noticeClosed
                  ? Icons.notifications_active_outlined
                  : Icons.notifications_off_outlined,
              post.noticeClosed
                  ? localizations.forumPostOpenNotice
                  : localizations.forumPostCloseNotice,
            ),
          ),
        if (post.canLimitLevel)
          PopupMenuItem(
            value: 'level',
            child: _menuRow(
              Icons.lock_outline_rounded,
              post.levelLimited
                  ? localizations.forumPostEditLevel
                  : localizations.forumPostSetLevel,
            ),
          ),
        if (post.canLimitLevel && post.levelLimited)
          PopupMenuItem(
            value: 'unlimitLevel',
            child: _menuRow(
              Icons.lock_open_rounded,
              localizations.forumPostUnlimitLevel,
            ),
          ),
        if (post.canLimitCost)
          PopupMenuItem(
            value: 'cost',
            child: _menuRow(
              Icons.toll_outlined,
              post.costLimited
                  ? localizations.forumPostEditCost
                  : localizations.forumPostSetCost,
            ),
          ),
        if (post.canLimitCost && post.costLimited)
          PopupMenuItem(
            value: 'unlimitCost',
            child: _menuRow(
              Icons.money_off_rounded,
              localizations.forumPostUnlimitCost,
            ),
          ),
        if (_canDelete(post))
          PopupMenuItem(
            value: 'delete',
            child: _menuRow(
                Icons.delete_outline_rounded, localizations.forumPostDelete,),
          ),
      ],
    );
  }

  Future<void> _openComposer() async {
    final post = _post;
    if (post == null) {
      return;
    }
    final posted = await showCommentComposer(
      context,
      chapterId: null,
      novelId: null,
      postId: post.id,
      forumId: post.forumId,
      page: _commentTotalPages,
      onlyAuthor: _onlyAuthor,
    );
    if (posted && mounted) {
      await _showNewestComments();
    }
  }

  Future<void> _share() async {
    final post = _post;
    if (post == null) {
      return;
    }
    final link = postShareLink(post.id);
    final text = post.title.isEmpty ? link : '${post.title}\n$link';
    final shared = await trySystemShare(text);
    if (shared || !mounted) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: link));
    if (!mounted) {
      return;
    }
    context.localizations().copied.toast();
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final post = _post;
    final paywall = _paywall;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          return;
        }
        context.pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            onPressed: () => context.pop(_changed),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: Text(
            paywall != null
                ? localizations.forumPaywallTitle
                : (post?.title.trim().isNotEmpty ?? false
                    ? ZhConversion.convert(post!.title)
                    : localizations.forumPost),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            if (post != null) ...[
              IconButton(
                onPressed: _openComposer,
                icon: const Icon(Icons.add_comment_rounded),
              ),
              _buildPostMenu(post, localizations),
              if (_canDelete(post) ||
                  post.canSetNotice ||
                  post.canLimitLevel ||
                  post.canLimitCost)
                _buildOwnerMenu(post, localizations),
              ShareIconButton(
                onPressed: _share,
                onLongPress: () => pinDesktopShortcut(
                  context,
                  shortcutId: 'post-${post.id}',
                  label:
                      post.title.isEmpty ? localizations.forumPost : post.title,
                  route: 'masiro://post?post_id=${post.id}',
                  iconUrl: post.authorAvatar,
                ),
              ),
            ],
          ],
        ),
        body: SafeArea(
          child: _loading && post == null && paywall == null
              ? const Center(child: AppLoadingIndicator())
              : paywall != null
                  ? ForumPostPaywallView(
                      paywall: paywall,
                      onPaid: () => _load(showLoading: false),
                    )
                  : post == null
                      ? _buildError(localizations)
                      : _buildBody(post),
        ),
      ),
    );
  }

  Widget _buildError(AppLocalizations localizations) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error ?? localizations.errorUnknown),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => unawaited(_load()),
              child: Text(localizations.retry),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(ForumPostDetail post) {
    final localizations = context.localizations();
    final theme = Theme.of(context);
    final created = post.createdAt == null
        ? ''
        : timeAgo(post.createdAt!.toIso8601String());
    return EasyRefresh(
      controller: _refreshController,
      header: classicHeader(context),
      onRefresh: () => _load(showLoading: false),
      child: NotificationListener<Notification>(
        onNotification: _onScroll,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              sliver: SliverToBoxAdapter(
                child: Column(
                  children: [
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: ForumAuthor(
                                    userId: post.userId,
                                    name: post.authorName,
                                    avatar: post.authorAvatar,
                                    avatarSize: 36,
                                    style: theme.textTheme.titleSmall,
                                  ),
                                ),
                                if (created.isNotEmpty)
                                  Text(created,
                                      style: theme.textTheme.labelSmall,),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              ZhConversion.convert(post.title),
                              style: theme.textTheme.titleLarge,
                            ),
                            const SizedBox(height: 10),
                            SelectionArea(
                              child: HtmlWidget(
                                linkifyHtmlUrls(
                                  ZhConversion.convert(post.contentHtml),
                                ),
                                onTapUrl: (url) =>
                                    openMasiroContentLink(context, url),
                                onTapImage: (image) =>
                                    openMasiroHtmlImage(context, image),
                              ),
                            ),
                            if (post.giveaway case final giveaway?) ...[
                              const SizedBox(height: 12),
                              ForumGiveawayCard(giveaway: giveaway),
                            ],
                            const SizedBox(height: 12),
                            InkWell(
                              onTap: _toggleLike,
                              borderRadius: BorderRadius.circular(16),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 4,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      post.liked
                                          ? Icons.thumb_up_alt_rounded
                                          : Icons.thumb_up_alt_outlined,
                                      size: 17,
                                      color: post.liked
                                          ? theme.colorScheme.primary
                                          : theme.colorScheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${post.likeCount}',
                                      style: post.liked
                                          ? TextStyle(
                                              color: theme.colorScheme.primary,)
                                          : null,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${localizations.comment} ($_commentTotal)',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        if (_commentTotalPages > 1)
                          PageIndicatorButton(
                            page: _commentPage,
                            totalPages: _commentTotalPages,
                            onPageSelected: (page) =>
                                unawaited(_loadComments(page: page)),
                          ),
                        FilterChip(
                          label: Text(localizations.forumOnlyAuthor),
                          selected: _onlyAuthor,
                          onSelected: (_) => unawaited(_toggleOnlyAuthor()),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              sliver: SliverList.builder(
                itemCount: _comments.length,
                itemBuilder: (context, index) {
                  final item = _comments[index];
                  return CommentCard(
                    key: ValueKey<int>(item.comment.id),
                    comment: item.comment,
                    page: item.page,
                    onlyAuthor: _onlyAuthor,
                    onPosted: () => unawaited(_refreshCommentPage(item.page)),
                  );
                },
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
              sliver: SliverToBoxAdapter(
                child: _buildCommentsFooter(localizations),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 评论列表末尾：载入中、失败重试或没有评论。
  Widget _buildCommentsFooter(AppLocalizations localizations) {
    final retry = _commentsError != null
        ? () => _loadComments(page: _commentPage)
        : _moreFailed
            ? _loadMoreComments
            : null;
    if (retry != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          children: [
            Text(_commentsError ?? localizations.errorNetwork),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => unawaited(retry()),
              child: Text(localizations.retry),
            ),
          ],
        ),
      );
    }
    if (_commentsLoading || _commentPage < _commentTotalPages) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(child: AppLoadingIndicator()),
      );
    }
    if (_comments.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Center(child: Text(localizations.forumNoComments)),
      );
    }
    return const SizedBox.shrink();
  }
}

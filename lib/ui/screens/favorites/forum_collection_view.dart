import 'dart:async';

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/bloc/global/user/user_state.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/network/post_collection_parser.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/failure.dart';
import 'package:masiro/data/repository/post_collection_cache.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/html_text.dart';
import 'package:masiro/misc/image_cache.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/responsive.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/step_scroll.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/widgets/cached_content_notice.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
import 'package:masiro/ui/widgets/message.dart';
import 'package:masiro/ui/widgets/selection_overlay.dart';

/// 收藏页「论坛收藏」子页：论坛/帖子两个胶囊子标签。
class ForumCollectionView extends StatefulWidget {
  const ForumCollectionView({
    super.key,
    required this.subTab,
    this.onCountChanged,
    this.selectedIds = const {},
    this.onToggleSelected,
  });

  final int subTab;

  /// 当前子页的收藏数量变化时回调；没有数据时为 null。
  final ValueChanged<int?>? onCountChanged;

  /// 多选中的论坛/帖子 id；非空时点击改为切换选中。
  final Set<int> selectedIds;
  final ValueChanged<int>? onToggleSelected;

  @override
  State<ForumCollectionView> createState() => ForumCollectionViewState();
}

class ForumCollectionViewState extends State<ForumCollectionView> {
  late final MasiroRepository _repository;
  final _cache = const PostCollectionCacheStore();
  final _forumScrollController = ScrollController();
  final _postScrollController = ScrollController();
  late final EasyRefreshController _refreshController;
  PostCollectionData? _data;
  String? _error;

  /// 有内容但最近一次更新失败的原因。
  Failure? _staleFailure;
  bool _loading = true;
  Future<bool>? _inFlight;
  bool _booted = false;
  int _generation = 0;
  int? _reportedCount;

  void _reportCount() {
    final data = _data;
    final count = data == null
        ? null
        : (widget.subTab == 0 ? data.forums.length : data.posts.length);
    if (count == _reportedCount) {
      return;
    }
    _reportedCount = count;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onCountChanged?.call(count);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _repository = getIt<MasiroRepository>();
    _refreshController = EasyRefreshController();
    forumCollectionRevision.addListener(_onForumCollectionChanged);
    unawaited(_boot());
  }

  void _onForumCollectionChanged() {
    if (mounted) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    forumCollectionRevision.removeListener(_onForumCollectionChanged);
    _forumScrollController.dispose();
    _postScrollController.dispose();
    _refreshController.dispose();
    super.dispose();
  }

  ScrollController get _currentScrollController =>
      widget.subTab == 0 ? _forumScrollController : _postScrollController;

  Future<int?> _currentAccountId() async {
    try {
      return (await getIt<UserRepository>().getCurrentUser())?.userId;
    } catch (_) {
      return null;
    }
  }

  Future<void> _boot() async {
    if (_booted) {
      return;
    }
    _booted = true;
    final generation = ++_generation;
    final accountId = await _currentAccountId();
    final cached = accountId == null ? null : await _cache.load(accountId);
    if (!mounted || generation != _generation) {
      return;
    }
    if (cached != null) {
      setState(() {
        _data = cached;
        _loading = false;
        _error = null;
      });
      unawaited(_load());
      return;
    }
    await _load();
  }

  /// 拉取收藏并返回是否成功；已有请求在途时等同一个结果。
  Future<bool> _load() {
    final inFlight = _inFlight;
    if (inFlight != null) {
      return inFlight;
    }
    final request = _fetch();
    _inFlight = request;
    return request.whenComplete(() {
      if (identical(_inFlight, request)) {
        _inFlight = null;
      }
    });
  }

  Future<bool> _fetch() async {
    final generation = _generation;
    final accountId = await _currentAccountId();
    if (_data == null && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await _repository.getPostCollection();
      if (!mounted || generation != _generation) {
        return false;
      }
      if (await _currentAccountId() != accountId) {
        return false;
      }
      final changed = _data == null || !_sameCollection(_data!, data);
      if (changed) {
        setState(() {
          _data = data;
          _loading = false;
          _error = null;
          _staleFailure = null;
        });
      } else if (_loading || _error != null || _staleFailure != null) {
        setState(() {
          _loading = false;
          _error = null;
          _staleFailure = null;
        });
      }
      if (accountId != null) {
        await _cache.save(accountId, data);
      }
      return true;
    } catch (error) {
      if (!mounted || generation != _generation) {
        return false;
      }
      if (_data == null) {
        setState(() {
          _loading = false;
          _error = toFailure(error).localizedMessage(context.localizations());
        });
      } else {
        setState(() {
          _loading = false;
          _staleFailure = toFailure(error);
        });
      }
      return false;
    }
  }

  void _resetForAccount() {
    ++_generation;
    _data = null;
    _error = null;
    _staleFailure = null;
    _loading = true;
    _inFlight = null;
    _booted = false;
    if (mounted) {
      setState(() {});
    }
    unawaited(_boot());
  }

  /// 收藏底栏双击时调用。
  void onDoubleTap() {
    if (_data == null) {
      unawaited(_load());
      return;
    }
    final scrollController = _currentScrollController;
    if (scrollController.hasClients && scrollController.offset > 0) {
      scrollController.animateOrJumpTo(
        context,
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
      return;
    }
    unawaited(_refreshController.callRefresh());
  }

  /// 当前子页的全部 id，用于全选。
  List<int> get itemIds {
    final data = _data;
    if (data == null) {
      return const [];
    }
    return widget.subTab == 0
        ? [for (final forum in data.forums) forum.id]
        : [for (final post in data.posts) post.id];
  }

  /// 多选分享用：按列表顺序给出标题和链接。
  List<({String title, String link})> shareItemsOf(Set<int> ids) {
    final data = _data;
    if (data == null) {
      return const [];
    }
    return widget.subTab == 0
        ? [
            for (final forum in data.forums)
              if (ids.contains(forum.id))
                (title: forum.title, link: forumShareLink(forum.id)),
          ]
        : [
            for (final post in data.posts)
              if (ids.contains(post.id))
                (title: post.title, link: postShareLink(post.id)),
          ];
  }

  /// 多选批量取消收藏用：不弹确认，也不提示单条结果。
  Future<bool> removeItem(int id) async {
    if (!itemIds.contains(id)) {
      // 已经在别处取消收藏。
      return true;
    }
    final isForum = widget.subTab == 0;
    final result = isForum
        ? await _repository.setForumFollow(
            forumId: id,
            follow: false,
            csrfToken: _data?.csrfToken,
          )
        : await _repository.setPostCollected(postId: id, collected: false);
    if (result.ok && mounted) {
      await _dropItem(id, isForum: isForum);
    }
    return result.ok;
  }

  Future<void> _dropItem(int id, {required bool isForum}) async {
    final current = _data;
    if (current == null) {
      return;
    }
    setState(() {
      _data = PostCollectionData(
        forums: isForum
            ? current.forums.where((item) => item.id != id).toList()
            : current.forums,
        posts: isForum
            ? current.posts
            : current.posts.where((item) => item.id != id).toList(),
        csrfToken: current.csrfToken,
      );
    });
    await _saveCache();
  }

  Future<void> _removeForum(ForumCollectionItem forum) async {
    final confirmed = await _confirmRemove();
    if (confirmed != true || !mounted) {
      return;
    }
    final result = await _repository.setForumFollow(
      forumId: forum.id,
      follow: false,
      csrfToken: _data?.csrfToken,
    );
    if (!mounted) {
      return;
    }
    if (!result.ok) {
      (result.msg ?? context.localizations().operationFailed).toast();
      return;
    }
    await _dropItem(forum.id, isForum: true);
    result.msg?.toast();
  }

  Future<void> _removePost(PostCollectionItem post) async {
    final confirmed = await _confirmRemove();
    if (confirmed != true || !mounted) {
      return;
    }
    final result = await _repository.setPostCollected(
      postId: post.id,
      collected: false,
    );
    if (!mounted) {
      return;
    }
    if (!result.ok) {
      (result.msg ?? context.localizations().operationFailed).toast();
      return;
    }
    await _dropItem(post.id, isForum: false);
    result.msg?.toast();
  }

  Future<bool?> _confirmRemove() {
    final localizations = context.localizations();
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(localizations.uncollect),
          content: Text(localizations.uncollectConfirm),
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
        );
      },
    );
  }

  Future<void> _saveCache() async {
    final accountId = await _currentAccountId();
    final data = _data;
    if (accountId != null && data != null) {
      await _cache.save(accountId, data);
    }
  }

  Future<void> _openForum(int forumId) async {
    await context.push(
      RoutePath.forumDetail,
      extra: {'forumId': forumId},
    );
    if (mounted) {
      unawaited(_load());
    }
  }

  Future<void> _openPost(int postId) async {
    await context.push(
      RoutePath.forumPost,
      extra: {'postId': postId},
    );
    if (mounted) {
      unawaited(_load());
    }
  }

  @override
  Widget build(BuildContext context) {
    _reportCount();
    return BlocListener<UserBloc, UserState>(
      listenWhen: (previous, current) =>
          previous.currentUser?.userId != current.currentUser?.userId,
      listener: (context, _) => _resetForAccount(),
      child: _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final localizations = context.localizations();
    if (_loading && _data == null) {
      return const Center(child: AppLoadingIndicator());
    }
    if (_data == null) {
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
    final list = EasyRefresh(
      controller: _refreshController,
      header: classicHeader(context),
      onRefresh: () async =>
          await _load() ? IndicatorResult.success : IndicatorResult.fail,
      child: widget.subTab == 0
          ? _buildForumList(context, _data!.forums, localizations)
          : _buildPostList(context, _data!.posts, localizations),
    );
    return Column(
      children: [
        if (_staleFailure case final failure?)
          CachedContentNotice(
            failure: failure,
            onRetry: _refreshController.callRefresh,
          ),
        Expanded(child: list),
      ],
    );
  }

  Widget _buildForumList(
    BuildContext context,
    List<ForumCollectionItem> forums,
    AppLocalizations localizations,
  ) {
    if (forums.isEmpty) {
      return _emptyList(context, localizations);
    }
    return GridView.builder(
      controller: _forumScrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(10),
      itemCount: forums.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: listGridColumns(MediaQuery.sizeOf(context).width),
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        mainAxisExtent: 120,
      ),
      itemBuilder: (context, index) {
        final forum = forums[index];
        final selecting = widget.selectedIds.isNotEmpty;
        final card = Card(
          clipBehavior: Clip.hardEdge,
          child: InkWell(
            onTap: () => selecting
                ? widget.onToggleSelected?.call(forum.id)
                : _openForum(forum.id),
            onLongPress: () => widget.onToggleSelected?.call(forum.id),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // 与小说收藏卡片一致：封面按 3:4 撑满卡片高度，
                  // 显式传宽高，避免鸿蒙上按原图比例拉伸。
                  final availableHeight = constraints.maxHeight.isFinite
                      ? constraints.maxHeight
                      : 120.0;
                  final coverHeight = availableHeight.clamp(60.0, 180.0);
                  final coverWidth = coverHeight * 3 / 4;
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                          width: coverWidth,
                          height: coverHeight,
                          child: forum.coverUrl.isEmpty
                              ? ColoredBox(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest,
                                )
                              : CachedImage(
                                  url: forum.coverUrl.toUrl(),
                                  width: coverWidth,
                                  height: coverHeight,
                                  fit: BoxFit.cover,
                                ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ZhConversion.convert(forum.title),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ],
                        ),
                      ),
                      // 多选时隐藏但保留占位，避免误触和文字跳动。
                      Visibility.maintain(
                        visible: !selecting,
                        child: IconButton(
                          tooltip: localizations.uncollect,
                          onPressed: () => _removeForum(forum),
                          icon: const Icon(Icons.remove_circle_outline_rounded),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
        return SelectableItemOverlay(
          selecting: selecting,
          selected: widget.selectedIds.contains(forum.id),
          margin: const EdgeInsets.all(4),
          child: card,
        );
      },
    );
  }

  Widget _buildPostList(
    BuildContext context,
    List<PostCollectionItem> posts,
    AppLocalizations localizations,
  ) {
    if (posts.isEmpty) {
      return _emptyList(context, localizations);
    }
    final columns = listGridColumns(MediaQuery.sizeOf(context).width);
    final rowCount = (posts.length / columns).ceil();
    return StepPrebuild(
      builder: (context, cacheExtent) => ListView.separated(
        controller: _postScrollController,
        cacheExtent: cacheExtent,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 18),
        itemCount: rowCount,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, rowIndex) {
          final start = rowIndex * columns;
          final end = start + columns > posts.length ? posts.length : start + columns;
          final rowPosts = posts.sublist(start, end);
          // 每行按内容自然高度排列，只有多列时才分栏；
          // 不用固定 GridView 高度，避免单列/大屏下卡片被拉高留空。
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var column = 0; column < columns; column++) ...[
                  if (column > 0) const SizedBox(width: 8),
                  Expanded(
                    child: column < rowPosts.length
                        ? _buildPostCard(rowPosts[column])
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildPostCard(PostCollectionItem post) {
    final selecting = widget.selectedIds.isNotEmpty;
    return SelectableItemOverlay(
      selecting: selecting,
      selected: widget.selectedIds.contains(post.id),
      child: _PostCollectionCard(
        post: post,
        onTap: () => selecting
            ? widget.onToggleSelected?.call(post.id)
            : _openPost(post.id),
        onLongPress: () => widget.onToggleSelected?.call(post.id),
        onRemove: selecting ? null : () => _removePost(post),
      ),
    );
  }

  Widget _emptyList(BuildContext context, AppLocalizations localizations) {
    return LayoutBuilder(
      builder: (context, constraints) => ListView(
        controller: _currentScrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: constraints.maxHeight,
            child: Message(message: localizations.noContentMessage),
          ),
        ],
      ),
    );
  }
}

class _PostCollectionCard extends StatelessWidget {
  const _PostCollectionCard({
    required this.post,
    required this.onTap,
    required this.onLongPress,
    required this.onRemove,
  });

  final PostCollectionItem post;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  /// 多选时为 `null`：隐藏按钮但保留占位。
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localizations = context.localizations();
    final preview = stripHtmlText(ZhConversion.convert(post.contentHtml));
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ClipOval(
                    child: post.authorAvatar.isEmpty
                        ? const SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(Icons.account_circle_outlined),
                          )
                        : CachedImage(
                            url: post.authorAvatar.toUrl(),
              cacheKind: ImageCacheKind.avatar,
                            width: 36,
                            height: 36,
                          ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                ZhConversion.convert(post.authorName),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall,
                              ),
                            ),
                            if (post.authorLevel > 0) ...[
                              const SizedBox(width: 6),
                              Text(
                                'lv${post.authorLevel}',
                                style: theme.textTheme.labelSmall,
                              ),
                            ],
                          ],
                        ),
                        if (post.timeText.isNotEmpty)
                          Text(
                            post.timeText,
                            style: theme.textTheme.labelSmall,
                          ),
                      ],
                    ),
                  ),
                  Visibility.maintain(
                    visible: onRemove != null,
                    child: IconButton(
                      tooltip: localizations.uncollect,
                      onPressed: onRemove,
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  if (post.tag.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        ZhConversion.convert(post.tag),
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      ZhConversion.convert(post.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              if (preview.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  preview,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ],
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.mode_comment_outlined,
                    size: 15,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text('${post.replyCount}'),
                  const SizedBox(width: 12),
                  Icon(
                    Icons.visibility_outlined,
                    size: 15,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text('${post.viewCount}'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

bool _sameCollection(PostCollectionData previous, PostCollectionData next) {
  return _encode(previous) == _encode(next);
}

String _encode(PostCollectionData data) {
  final buffer = StringBuffer();
  for (final forum in data.forums) {
    buffer.write('f:${forum.id}|${forum.title}|${forum.coverUrl};');
  }
  for (final post in data.posts) {
    buffer.write(
      'p:${post.id}|${post.userId}|${post.authorName}|${post.authorAvatar}|'
      '${post.authorLevel}|${post.timeText}|${post.tag}|${post.title}|'
      '${post.contentHtml}|${post.replyCount}|${post.viewCount};',
    );
  }
  return buffer.toString();
}

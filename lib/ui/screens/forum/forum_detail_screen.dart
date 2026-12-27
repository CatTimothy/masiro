import 'dart:async';

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/network/forum_parser.dart';
import 'package:masiro/data/repository/history_repository.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/post_collection_cache.dart';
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
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/share.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/screens/forum/forum_widgets.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
import 'package:masiro/ui/widgets/share_icon_button.dart';

/// 原生论坛详情：论坛头、置顶、全部/精华、帖子列表和分页。
class ForumDetailScreen extends StatefulWidget {
  const ForumDetailScreen({super.key, required this.forumId});

  final int forumId;

  @override
  State<ForumDetailScreen> createState() => _ForumDetailScreenState();
}

class _ForumDetailScreenState extends State<ForumDetailScreen> {
  late final MasiroRepository _repository;
  late final ScrollController _scrollController;
  late final EasyRefreshController _refreshController;
  ForumDetail? _detail;
  List<ForumPostItem> _posts = const [];
  bool _loading = true;
  bool _hasMore = false;
  bool _following = false;
  int _followCount = 0;
  int _page = 1;
  int _type = 1;
  int _order = 1;
  String _keyword = '';
  String? _error;
  bool _historyRecorded = false;
  int? _accountId;

  @override
  void initState() {
    super.initState();
    _repository = getIt<MasiroRepository>();
    _scrollController = ScrollController();
    _refreshController = EasyRefreshController();
    unawaited(_load());
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _refreshController.dispose();
    super.dispose();
  }

  Future<void> _load({bool showLoading = true, bool refresh = false}) async {
    if (showLoading) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final detail = await _repository.getForumDetail(widget.forumId);
      final posts = await _repository.loadForumPosts(
        forumId: widget.forumId,
        csrfToken: detail.csrfToken,
        page: 1,
        type: _type,
        order: _order,
        keyword: _keyword,
      );
      final accountId =
          (await getIt<UserRepository>().getCurrentUser())?.userId;
      if (!mounted) {
        return;
      }
      final prefs = PreferencesRepository();
      final normalized = [
        for (final post in posts) _applyLocalLike(post, accountId, prefs),
      ];
      setState(() {
        _accountId = accountId;
        _detail = detail;
        _posts = normalized;
        _page = 1;
        _hasMore = posts.length >= 10;
        _following = detail.followed;
        _followCount = detail.followCount;
        _loading = false;
        _error = null;
      });
      _recordHistory(detail);
      if (showLoading && _scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      final message = toFailure(error).localizedMessage(context.localizations());
      if (_detail != null) {
        setState(() {
          _loading = false;
          _error = null;
        });
        if (refresh) {
          message.toast();
        }
        return;
      }
      setState(() {
        _loading = false;
        _error = message;
      });
    }
  }

  Future<IndicatorResult> _loadMore() async {
    final detail = _detail;
    if (detail == null || !_hasMore) {
      return IndicatorResult.noMore;
    }
    try {
      final posts = await _repository.loadForumPosts(
        forumId: widget.forumId,
        csrfToken: detail.csrfToken,
        page: _page + 1,
        type: _type,
        order: _order,
        keyword: _keyword,
      );
      if (!mounted) {
        return IndicatorResult.fail;
      }
      final prefs = PreferencesRepository();
      final normalized = [
        for (final post in posts) _applyLocalLike(post, _accountId, prefs),
      ];
      setState(() {
        _posts = [..._posts, ...normalized];
        _page++;
        _hasMore = posts.length >= 10;
      });
      return _hasMore ? IndicatorResult.success : IndicatorResult.noMore;
    } catch (error) {
      if (!mounted) {
        return IndicatorResult.fail;
      }
      toFailure(error).localizedMessage(context.localizations()).toast();
      return IndicatorResult.fail;
    }
  }

  void _recordHistory(ForumDetail detail) {
    if (_historyRecorded) {
      return;
    }
    _historyRecorded = true;
    unawaited(() async {
      try {
        final user = await getIt<UserRepository>().getCurrentUser();
        await HistoryRepository().recordForumOpen(
          userId: user?.userId ?? defaultUserId,
          forumId: detail.id,
          title: detail.title,
          coverUrl: detail.coverUrl.isNotEmpty
              ? detail.coverUrl.toUrl()
              : detail.backgroundUrl.isNotEmpty
                  ? detail.backgroundUrl.toUrl()
                  : '',
        );
      } catch (error) {
        if (getIt.isRegistered<Logger>()) {
          getIt<Logger>().w('record forum open history failed: $error');
        }
      }
    }());
  }

  Future<void> _toggleFollow() async {
    final detail = _detail;
    if (detail == null) {
      return;
    }
    final next = !_following;
    final result = await _repository.setForumFollow(
      forumId: detail.id,
      follow: next,
      csrfToken: detail.csrfToken,
    );
    if (!mounted) {
      return;
    }
    if (!result.ok) {
      (result.msg ?? context.localizations().errorUnknown).toast();
      return;
    }
    setState(() {
      _following = next;
      if (next) {
        _followCount++;
      } else if (_followCount > 0) {
        _followCount--;
      }
    });
    await invalidateForumCollectionCache();
  }

  Future<void> _openPost(int postId) async {
    final changed = await context.push<bool>(
      RoutePath.forumPost,
      extra: {'postId': postId},
    );
    if (!mounted) {
      return;
    }
    if (changed ?? false) {
      await _load(showLoading: false);
      return;
    }
    _syncLikesFromLocal();
  }

  void _syncLikesFromLocal() {
    final accountId = _accountId;
    if (accountId == null) {
      return;
    }
    final prefs = PreferencesRepository();
    var changed = false;
    final next = <ForumPostItem>[];
    for (final post in _posts) {
      final updated = _applyLocalLike(post, accountId, prefs);
      if (updated.thumbUp != post.thumbUp || updated.liked != post.liked) {
        changed = true;
      }
      next.add(updated);
    }
    if (changed) {
      setState(() => _posts = next);
    }
  }

  Future<void> _toggleLike(ForumPostItem post) async {
    final detail = _detail;
    if (detail == null) {
      return;
    }
    final liked = !post.liked;
    final result = await _repository.setPostLike(
      postId: post.id,
      liked: liked,
      csrfToken: detail.csrfToken,
    );
    if (!mounted) {
      return;
    }
    if (result.ok || result.alreadyDone) {
      final count = result.num ??
          (result.alreadyDone
              ? post.thumbUp
              : (liked
                  ? post.thumbUp + 1
                  : (post.thumbUp > 0 ? post.thumbUp - 1 : 0)));
      setState(() {
        _posts = [
          for (final item in _posts)
            item.id == post.id
                ? item.copyWith(thumbUp: count, liked: liked)
                : item,
        ];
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

  ForumPostItem _applyLocalLike(
    ForumPostItem post,
    int? accountId,
    PreferencesRepository prefs,
  ) {
    if (accountId == null) {
      return post;
    }
    final liked = prefs.forumPostLiked(accountId, post.id);
    final count = prefs.forumPostLikeCount(accountId, post.id);
    if (liked == null && count == null) {
      return post;
    }
    return post.copyWith(
      liked: liked ?? post.liked,
      thumbUp: count ?? post.thumbUp,
    );
  }

  Future<void> _searchPosts() async {
    final controller = TextEditingController(text: _keyword);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final localizations = dialogContext.localizations();
        return AlertDialog(
          content: TextField(
            controller: controller,
            autofocus: true,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: localizations.forumPostSearchHint,
            ),
            onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(localizations.cancel),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text),
              child: Text(localizations.confirm),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (!mounted || result == null) {
      return;
    }
    setState(() => _keyword = result.trim());
    await _load();
  }

  Future<void> _openNewPost() async {
    final detail = _detail;
    if (detail == null) {
      return;
    }
    await context.push(
      RoutePath.forumPostEditor,
      extra: {
        'forumId': detail.id,
        'csrfToken': detail.csrfToken,
      },
    );
    if (mounted) {
      unawaited(_load(showLoading: false));
    }
  }

  Future<void> _share() async {
    final detail = _detail;
    if (detail == null) {
      return;
    }
    final link = forumShareLink(detail.id);
    final text = detail.title.isEmpty ? link : '${detail.title} $link';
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
    final detail = _detail;
    return Scaffold(
      appBar: AppBar(
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(
          detail?.title.isNotEmpty ?? false
              ? ZhConversion.convert(detail!.title)
              : localizations.forum,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (detail != null)
            IconButton(
              tooltip: localizations.forumNewPost,
              onPressed: _openNewPost,
              icon: const Icon(Icons.edit_note_rounded),
            ),
          if (detail != null)
            ShareIconButton(
              onPressed: _share,
              onLongPress: () => pinDesktopShortcut(
                context,
                shortcutId: 'forum-${detail.id}',
                label: detail.title.isEmpty
                    ? localizations.forum
                    : detail.title,
                route: 'masiro://forum?forum_id=${detail.id}',
                iconUrl: detail.coverUrl.isNotEmpty
                    ? detail.coverUrl
                    : detail.backgroundUrl,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: _loading && detail == null
            ? const Center(child: AppLoadingIndicator())
            : detail == null
                ? _buildError(localizations)
                : _buildBody(detail),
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

  Widget _buildBody(ForumDetail detail) {
    final localizations = context.localizations();
    return EasyRefresh(
      controller: _refreshController,
      header: classicHeader(context),
      footer: classicFooter(context),
      onRefresh: () => _load(showLoading: false, refresh: true),
      onLoad: _loadMore,
      child: ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
        children: [
          _buildHeader(detail),
          if (detail.pinnedPosts.isNotEmpty) _buildPinned(detail),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChoiceChip(
                label: Text(localizations.filterAll),
                selected: _type == 1,
                onSelected: (_) {
                  if (_type == 1) {
                    return;
                  }
                  setState(() => _type = 1);
                  unawaited(_load());
                },
              ),
              ChoiceChip(
                label: Text(localizations.forumRefinement),
                selected: _type == 2,
                onSelected: (_) {
                  if (_type == 2) {
                    return;
                  }
                  setState(() => _type = 2);
                  unawaited(_load());
                },
              ),
              IconButton(
                tooltip: localizations.forumPostSearchHint,
                onPressed: _searchPosts,
                icon: const Icon(Icons.search_rounded),
              ),
              PopupMenuButton<int>(
                tooltip: localizations.sortBy,
                icon: const Icon(Icons.sort_rounded),
                initialValue: _order,
                onSelected: (value) {
                  if (value == _order) {
                    return;
                  }
                  setState(() => _order = value);
                  unawaited(_load());
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 1,
                    child: Text(localizations.forumSortReplies),
                  ),
                  PopupMenuItem(
                    value: 2,
                    child: Text(localizations.forumSortPublished),
                  ),
                ],
              ),
            ],
          ),
          if (_keyword.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${localizations.forumPostSearchHint}: $_keyword',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() => _keyword = '');
                      unawaited(_load());
                    },
                    child: Text(localizations.clearSearch),
                  ),
                ],
              ),
            ),
          if (_posts.isEmpty)
            SizedBox(
              height: 180,
              child: Center(child: Text(localizations.forumNoPosts)),
            )
          else
            for (final post in _posts)
              ForumPostCard(
                post: post,
                onLike: () => _toggleLike(post),
                onTap: () => _openPost(post.id),
              ),
        ],
      ),
    );
  }

  Widget _buildHeader(ForumDetail detail) {
    final theme = Theme.of(context);
    final background = detail.backgroundUrl.isNotEmpty
        ? detail.backgroundUrl
        : detail.coverUrl;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: 190,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (background.isEmpty)
              ColoredBox(color: theme.colorScheme.surfaceContainerHighest)
            else
              CachedImage(url: background.toUrl(), fit: BoxFit.cover),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.black26, Colors.black87],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      width: 78,
                      height: 108,
                      child: detail.coverUrl.isEmpty
                          ? const ColoredBox(color: Colors.black26)
                          : CachedImage(
                              url: detail.coverUrl.toUrl(),
                              fit: BoxFit.cover,
                            ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ZhConversion.convert(detail.title),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '$_followCount${context.localizations().forumStatFollow}  '
                          '${detail.postCount}${context.localizations().forumStatPosts}  '
                          '${detail.viewCount}${context.localizations().forumStatViews}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: _toggleFollow,
                              icon: Icon(
                                _following
                                    ? Icons.check_rounded
                                    : Icons.add_rounded,
                                size: 18,
                              ),
                              label: Text(
                                _following
                                    ? context.localizations().forumFollowed
                                    : context.localizations().forumFollow,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPinned(ForumDetail detail) {
    final theme = Theme.of(context);
    final localizations = context.localizations();
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(localizations.forumPinned, style: theme.textTheme.labelLarge),
            for (final item in detail.pinnedPosts)
              InkWell(
                onTap: () => unawaited(_openPost(item.id)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      Icon(
                        Icons.push_pin_outlined,
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          ZhConversion.convert(item.title),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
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

import 'dart:async';

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/bloc/global/user/user_state.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/network/forum_list_merge.dart';
import 'package:masiro/data/network/forum_parser.dart';
import 'package:masiro/data/repository/forum_list_page_cache.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/notice_badge_cache_store.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/responsive.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/scroll_reset_notifier.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:masiro/ui/widgets/forum_action_menu.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
import 'package:masiro/ui/widgets/sync_status_icon.dart';

/// 论坛底栏：论坛列表、搜索和分页。
class ForumListScreen extends StatefulWidget {
  const ForumListScreen({super.key});

  @override
  State<ForumListScreen> createState() => _ForumListScreenState();
}

class _ForumListScreenState extends State<ForumListScreen> {
  late final MasiroRepository _repository;
  late final ScrollController _scrollController;
  late final EasyRefreshController _refreshController;
  late final TextEditingController _searchController;
  final _cache = const ForumListPageCacheStore();
  ForumListPage? _data;
  List<ForumListPage> _pages = const [];
  String? _error;
  bool _loading = true;
  int _page = 1;
  String _keyword = '';
  bool _hasUnreadNotices = false;
  bool _loadingUnreadNotices = false;
  bool _reloadUnreadAfterCurrent = false;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    _repository = getIt<MasiroRepository>();
    _scrollController = ScrollController();
    _refreshController = EasyRefreshController();
    _searchController = TextEditingController();
    ScrollResetNotifier.instance.register('forum', _onDoubleTap);
    unawaited(_boot());
    unawaited(_loadUnreadNotices());
  }

  @override
  void dispose() {
    ScrollResetNotifier.instance.unregister('forum');
    _scrollController.dispose();
    _refreshController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    final accountId = await _currentAccountId();
    final cached =
        accountId == null ? null : await _cache.loadAll(accountId);
    if (!mounted) {
      return;
    }
    if (cached != null && cached.isNotEmpty && _keyword.isEmpty) {
      final deduped = dedupeForumListPages(cached);
      final merged = _mergePages(deduped);
      setState(() {
        _pages = deduped;
        _data = merged;
        _page = merged.page;
        _loading = false;
        _error = null;
      });
      unawaited(_revalidateAllPages());
      return;
    }
    await _load();
  }

  /// 与首页一致：右上角消息铃铛的未读红点。
  Future<void> _loadUnreadNotices() async {
    if (_loadingUnreadNotices) {
      _reloadUnreadAfterCurrent = true;
      return;
    }
    _loadingUnreadNotices = true;
    try {
      final current = await getIt<UserRepository>().getCurrentUser();
      final userId = current?.userId ?? 0;
      final cached =
          await const NoticeBadgeCacheStore().load(userId);
      if (cached != null && mounted && cached != _hasUnreadNotices) {
        setState(() => _hasUnreadNotices = cached);
      }
      final unread =
          await _repository.hasUnreadNotices(userId: userId);
      if (!mounted) {
        return;
      }
      final after = await getIt<UserRepository>().getCurrentUser();
      if (after?.userId != current?.userId) {
        return;
      }
      await const NoticeBadgeCacheStore().save(userId, unread);
      if (!mounted) {
        return;
      }
      if (_hasUnreadNotices != unread) {
        setState(() => _hasUnreadNotices = unread);
      }
    } catch (_) {
      // 未读数量失败不影响论坛列表。
    } finally {
      _loadingUnreadNotices = false;
      if (_reloadUnreadAfterCurrent) {
        _reloadUnreadAfterCurrent = false;
        unawaited(_loadUnreadNotices());
      }
    }
  }

  Future<void> _openNotices() async {
    await context.push(RoutePath.notices);
    if (!mounted) {
      return;
    }
    unawaited(_loadUnreadNotices());
  }

  Future<int?> _currentAccountId() async {
    try {
      return (await getIt<UserRepository>().getCurrentUser())?.userId;
    } catch (_) {
      return null;
    }
  }

  ForumListPage _mergePages(List<ForumListPage> pages) {
    return mergeForumListPages(pages);
  }

  /// 打开论坛页时后台核对全部页；全部未变就不重绘。
  Future<void> _revalidateAllPages({
    ForumListPage? firstPage,
    bool showError = false,
  }) async {
    if (_keyword.isNotEmpty) {
      return;
    }
    try {
      final pages = <ForumListPage>[];
      final first =
          firstPage ?? await _repository.getForumList(page: 1, keyword: '');
      if (!mounted || _keyword.isNotEmpty) {
        return;
      }
      pages.add(first);
      var totalPages = first.totalPages;
      for (var page = 2; page <= totalPages; page++) {
        final next = await _repository.getForumList(
          page: page,
          keyword: '',
        );
        if (!mounted || _keyword.isNotEmpty) {
          return;
        }
        pages.add(next);
        if (next.totalPages > totalPages) {
          totalPages = next.totalPages;
        }
      }
      final deduped = dedupeForumListPages(pages);
      final merged = _mergePages(deduped);
      if (_data != null && _sameForumPage(_data!, merged)) {
        return;
      }
      setState(() {
        _pages = deduped;
        _data = merged;
        _page = merged.page;
        _error = null;
      });
      await _saveCache(pages);
    } catch (error) {
      if (!mounted) {
        return;
      }
      if (showError) {
        toFailure(error)
            .localizedMessage(context.localizations())
            .toast();
      }
    }
  }

  Future<void> _saveCache(List<ForumListPage> pages) async {
    if (_keyword.isNotEmpty || pages.isEmpty) {
      return;
    }
    try {
      final accountId = await _currentAccountId();
      if (accountId != null) {
        await _cache.saveAll(accountId, pages);
      }
    } catch (_) {}
  }

  void _onDoubleTap() {
    if (_data == null) {
      unawaited(_load());
      return;
    }
    if (_scrollController.hasClients && _scrollController.offset > 0) {
      _scrollController.animateOrJumpTo(
        context,
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
      return;
    }
    unawaited(_refreshController.callRefresh());
  }

  Future<void> _load({bool showLoading = true, bool refresh = false}) async {
    if (showLoading) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await _repository.getForumList(
        page: _page,
        keyword: _keyword,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _pages = [data];
        _data = data;
        _page = data.page;
        _loading = false;
        _error = null;
      });
      if (showLoading && _scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
      unawaited(_saveCache([data]));
      if (_keyword.isEmpty) {
        unawaited(_revalidateAllPages(firstPage: data));
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      final message = toFailure(error).localizedMessage(context.localizations());
      if (_data != null) {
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

  void _submitSearch() {
    setState(() {
      _keyword = _searchController.text.trim();
      _page = 1;
    });
    unawaited(_load());
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _keyword = '';
      _page = 1;
    });
    unawaited(_load());
  }

  Future<void> _refresh() async {
    if (_keyword.isNotEmpty) {
      _page = 1;
      await _load(showLoading: false, refresh: true);
      return;
    }
    await _revalidateAllPages(showError: true);
  }

  Future<IndicatorResult> _loadMore() async {
    if (_loadingMore) {
      return IndicatorResult.none;
    }
    final data = _data;
    if (data == null || data.page >= data.totalPages) {
      return IndicatorResult.noMore;
    }
    _loadingMore = true;
    try {
      final next = await _repository.getForumList(
        page: data.page + 1,
        keyword: _keyword,
      );
      if (!mounted) {
        return IndicatorResult.fail;
      }
      final nextPages = dedupeForumListPages([
        ..._pages.where((page) => page.page != next.page),
        next,
      ]);
      setState(() {
        _pages = nextPages;
        _page = next.page;
        _data = _mergePages(nextPages);
      });
      unawaited(_saveCache(nextPages));
      return next.page < next.totalPages
          ? IndicatorResult.success
          : IndicatorResult.noMore;
    } catch (error) {
      if (!mounted) {
        return IndicatorResult.fail;
      }
      toFailure(error).localizedMessage(context.localizations()).toast();
      return IndicatorResult.fail;
    } finally {
      _loadingMore = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return BlocListener<UserBloc, UserState>(
      listenWhen: (previous, current) =>
          previous.currentUser?.userId != current.currentUser?.userId,
      listener: (context, _) => unawaited(_loadUnreadNotices()),
      child: Scaffold(
      appBar: AppBar(
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(localizations.forum),
        actions: [
          IconButton(
            tooltip: Localizations.localeOf(context)
                    .languageCode
                    .startsWith('zh')
                ? '消息'
                : 'Messages',
            onPressed: _openNotices,
            icon: _hasUnreadNotices
                ? Badge(
                    smallSize: 8,
                    backgroundColor: Theme.of(context).colorScheme.error,
                    child: const Icon(Icons.notifications_none_rounded),
                  )
                : const Icon(Icons.notifications_none_rounded),
          ),
          const SyncStatusIcon(),
          IconButton(
            tooltip: localizations.history,
            onPressed: () => context.push(RoutePath.history),
            icon: const Icon(Icons.history_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _submitSearch(),
                decoration: InputDecoration(
                  hintText: localizations.forumSearchHint,
                  prefixIcon: IconButton(
                    onPressed: _submitSearch,
                    icon: const Icon(Icons.search_rounded),
                  ),
                  suffixIcon: _keyword.isEmpty && _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: _clearSearch,
                          icon: const Icon(Icons.close_rounded),
                        ),
                  isDense: true,
                  border: const OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(24)),
                  ),
                ),
              ),
            ),
            Expanded(child: _buildBody(localizations)),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildBody(AppLocalizations localizations) {
    if (_loading) {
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
    final data = _data!;
    return EasyRefresh(
      controller: _refreshController,
      header: classicHeader(context),
      footer: classicFooter(context),
      onRefresh: _refresh,
      onLoad: _loadMore,
      child: data.forums.isEmpty
          ? ListView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 18),
              children: [
                SizedBox(
                  height: 260,
                  child: Center(child: Text(localizations.forumNoForums)),
                ),
              ],
            )
          : GridView.builder(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 18),
              itemCount: data.forums.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                // 论坛专用列数：比首页稀疏，大屏仍逐步增加，最多 4 列。
                crossAxisCount: forumGridColumns(
                  MediaQuery.sizeOf(context).width,
                ),
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 16 / 9,
              ),
              itemBuilder: (context, index) => _buildCard(data.forums[index]),
            ),
    );
  }

  Widget _buildCard(ForumListItem item) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(
          RoutePath.forumDetail,
          extra: {'forumId': item.id},
        ),
        onLongPress: () => showForumActionMenu(
          context,
          forumId: item.id,
          title: ZhConversion.convert(item.title),
        ),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (item.coverUrl.isEmpty)
                ColoredBox(color: theme.colorScheme.surfaceContainerHighest)
              else
                CachedImage(url: item.coverUrl.toUrl(), fit: BoxFit.cover),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.transparent, Colors.black87],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      ZhConversion.convert(item.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (item.brief.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        ZhConversion.convert(item.brief),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

}

bool _sameForumPage(ForumListPage previous, ForumListPage next) {
  if (previous.page != next.page ||
      previous.totalPages != next.totalPages ||
      previous.forums.length != next.forums.length) {
    return false;
  }
  for (var i = 0; i < previous.forums.length; i++) {
    final a = previous.forums[i];
    final b = next.forums[i];
    if (a.id != b.id ||
        a.title != b.title ||
        a.brief != b.brief ||
        a.coverUrl != b.coverUrl) {
      return false;
    }
  }
  return true;
}

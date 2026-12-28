import 'dart:async';
import 'dart:math' as math;

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/bloc/global/user/user_state.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_bloc.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_event.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_state.dart';
import 'package:masiro/data/repository/collection_store.dart';
import 'package:masiro/data/repository/favorites_repository.dart';
import 'package:masiro/data/repository/model/favorites_order.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/model/search_request.dart';
import 'package:masiro/data/repository/novel_blacklist_store.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/favorites_revisit_notifier.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/responsive.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/scroll_reset_notifier.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/ui/screens/favorites/forum_collection_view.dart';
import 'package:masiro/ui/widgets/error_message.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
import 'package:masiro/ui/widgets/message.dart';
import 'package:masiro/ui/widgets/novel_summary_card.dart';
import 'package:masiro/ui/widgets/sync_status_icon.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key, this.initialPage = 0});

  /// 0=小说收藏，1=论坛收藏，2=帖子收藏。
  final int initialPage;

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  late final EasyRefreshController _easyRefreshController;
  final _scrollController = ScrollController();
  final _forumForumKey = GlobalKey<ForumCollectionViewState>();
  final _forumPostKey = GlobalKey<ForumCollectionViewState>();
  late final PageController _pageController;
  int _pageIndex = 0;
  int _forumSubTab = 0;
  final Set<int> _removingNovelIds = <int>{};
  final _favoritesRepository = getIt<FavoritesRepository>();
  FavoritesScreenBloc? _favoritesBloc;

  /// 论坛 / 帖子收藏的数量，加载完才有值。
  final List<int?> _forumCounts = [null, null];
  static const _topTabDuration = Duration(milliseconds: 300);
  static const _topTabCurve = Curves.ease;

  @override
  void initState() {
    super.initState();
    _easyRefreshController = EasyRefreshController();
    final initialPage = widget.initialPage.clamp(0, 2).toInt();
    _pageIndex = initialPage;
    _forumSubTab = initialPage > 0 ? initialPage - 1 : 0;
    _pageController = PageController(initialPage: initialPage);
    ScrollResetNotifier.instance.register('favorites', _onDoubleTap);
    NovelBlacklistStore.instance.addListener(_onBlacklistChanged);
    CollectionStore.instance.addListener(_onCollectionChanged);
    favoritesRevisit.addListener(_onFavoritesRevisit);
    unawaited(NovelBlacklistStore.instance.ensureLoaded());
  }

  void _onBlacklistChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onCollectionChanged() {
    if (!mounted || !_favoritesRepository.needsRefresh) {
      return;
    }
    _favoritesBloc?.add(FavoritesScreenRevalidationRequested());
  }

  void _onFavoritesRevisit() {
    if (!mounted) {
      return;
    }
    _favoritesBloc?.add(FavoritesScreenHistoryChanged());
    _favoritesBloc?.add(FavoritesScreenRevalidationRequested());
  }

  /// 双击收藏 tab：不在顶部回顶部，已在顶部刷新。
  void _onDoubleTap() {
    if (_pageIndex == 1) {
      _forumForumKey.currentState?.onDoubleTap();
      return;
    }
    if (_pageIndex == 2) {
      _forumPostKey.currentState?.onDoubleTap();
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
    _easyRefreshController.callRefresh();
  }

  @override
  void dispose() {
    ScrollResetNotifier.instance.unregister('favorites');
    NovelBlacklistStore.instance.removeListener(_onBlacklistChanged);
    CollectionStore.instance.removeListener(_onCollectionChanged);
    favoritesRevisit.removeListener(_onFavoritesRevisit);
    _scrollController.dispose();
    _easyRefreshController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Material(
      child: SafeArea(
        child: BlocProvider(
          create: (_) {
            final bloc = FavoritesScreenBloc()..add(FavoritesScreenRequested());
            _favoritesBloc = bloc;
            return bloc;
          },
          child: BlocListener<UserBloc, UserState>(
            listenWhen: (previous, current) =>
                previous.currentUser?.userId != current.currentUser?.userId,
            listener: (context, _) {
              context
                  .read<FavoritesScreenBloc>()
                  .add(FavoritesScreenRequested());
            },
            child: Column(
              children: [
                _buildHeader(context, localizations),
                _buildCollectionTabs(context, localizations),
                Expanded(
                  child: PageView(
                    controller: _pageController,
                    onPageChanged: (index) {
                      if (!mounted) {
                        return;
                      }
                      setState(() {
                        _pageIndex = index;
                        if (index > 0) {
                          _forumSubTab = index - 1;
                        }
                      });
                    },
                    children: [
                      BlocBuilder<FavoritesScreenBloc, FavoritesScreenState>(
                        builder: (context, state) {
                          return switch (state) {
                            FavoritesScreenInitialState() =>
                              buildLoadingBody(context),
                            FavoritesScreenErrorState() =>
                              buildErrorBody(context, state),
                            FavoritesScreenLoadedState() =>
                              buildBody(context, state),
                          };
                        },
                      ),
                      ForumCollectionView(
                        key: _forumForumKey,
                        subTab: 0,
                        onCountChanged: (count) => _setForumCount(0, count),
                      ),
                      ForumCollectionView(
                        key: _forumPostKey,
                        subTab: 1,
                        onCountChanged: (count) => _setForumCount(1, count),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _setForumCount(int subTab, int? count) {
    if (mounted && _forumCounts[subTab] != count) {
      setState(() => _forumCounts[subTab] = count);
    }
  }

  List<Novel> _visibleNovels(List<Novel> novels) => novels
      .where((novel) => !NovelBlacklistStore.instance.contains(novel.id))
      .toList();

  Widget _buildCount(BuildContext context, String text) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  /// 小说收藏右侧：总数 + 排序/筛选菜单。
  Widget _buildNovelTools(AppLocalizations localizations) {
    return BlocBuilder<FavoritesScreenBloc, FavoritesScreenState>(
      builder: (context, state) {
        if (state is! FavoritesScreenLoadedState) {
          return const SizedBox.shrink();
        }
        final total = _visibleNovels(state.novels).length;
        final shown = _visibleNovels(state.arranged).length;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildCount(
              context,
              state.filter == FavoritesFilter.all
                  ? localizations.favoritesCount(total)
                  : '$shown / $total',
            ),
            _buildOrderMenu(context, state, localizations),
          ],
        );
      },
    );
  }

  Widget _buildOrderMenu(
    BuildContext context,
    FavoritesScreenLoadedState state,
    AppLocalizations localizations,
  ) {
    final bloc = context.read<FavoritesScreenBloc>();
    return PopupMenuButton<FavoritesScreenOrderChanged>(
      tooltip: localizations.sortBy,
      icon: const Icon(Icons.sort_rounded),
      onSelected: (event) {
        bloc.add(event);
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
      },
      itemBuilder: (context) => [
        for (final sort in FavoritesSort.values)
          CheckedPopupMenuItem(
            value: FavoritesScreenOrderChanged(sort: sort),
            checked: sort == state.sort,
            child: Text(
              switch (sort) {
                FavoritesSort.recentRead =>
                  localizations.favoritesSortRecentRead,
                FavoritesSort.updated => localizations.favoritesSortUpdated,
                FavoritesSort.title => localizations.favoritesSortTitle,
                FavoritesSort.site => localizations.favoritesSortSite,
              },
            ),
          ),
        const PopupMenuDivider(),
        for (final filter in FavoritesFilter.values)
          CheckedPopupMenuItem(
            value: FavoritesScreenOrderChanged(filter: filter),
            checked: filter == state.filter,
            child: Text(
              switch (filter) {
                FavoritesFilter.all => localizations.favoritesFilterAll,
                FavoritesFilter.read => localizations.favoritesFilterRead,
                FavoritesFilter.unread => localizations.favoritesFilterUnread,
              },
            ),
          ),
      ],
    );
  }

  /// 小说收藏进阅读记录；论坛收藏只看打开过的论坛和帖子。
  void _openHistory(BuildContext context) {
    context.push(
      RoutePath.history,
      extra: _pageIndex == 0 ? {'tab': 1} : {'forumOnly': true},
    );
  }

  void _selectTopTab(int index) {
    if (index == 0) {
      _goToPage(
        0,
        duration: _topTabDuration,
        curve: _topTabCurve,
      );
      return;
    }
    _goToPage(
      _forumSubTab == 0 ? 1 : 2,
      duration: _topTabDuration,
      curve: _topTabCurve,
    );
  }

  void _selectForumSubTab(int index) {
    _goToPage(index + 1);
  }

  void _goToPage(
    int index, {
    Duration duration = const Duration(milliseconds: 220),
    Curve curve = Curves.easeOutCubic,
  }) {
    if (_pageIndex == index) {
      return;
    }
    setState(() {
      _pageIndex = index;
      if (index > 0) {
        _forumSubTab = index - 1;
      }
    });
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: duration,
        curve: curve,
      );
    }
  }

  Widget _buildCollectionTabs(
    BuildContext context,
    AppLocalizations localizations,
  ) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 12, 4),
      child: SizedBox(
        height: 48,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: _buildCollectionTopTabs(
                context,
                localizations,
              ),
            ),
            if (_pageIndex == 0)
              SizedBox(
                height: 48,
                child: _buildNovelTools(localizations),
              )
            else
              SizedBox(
                height: 48,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_forumCounts[_forumSubTab] case final count?)
                      _buildCount(context, localizations.favoritesCount(count)),
                    Material(
                      color: theme.colorScheme.surfaceContainerHighest,
                      shape: const StadiumBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: SizedBox(
                        height: 34,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _capsuleTab(
                              context,
                              localizations.forum,
                              _forumSubTab == 0,
                              () => _selectForumSubTab(0),
                              radius: const BorderRadius.horizontal(
                                left: Radius.circular(17),
                              ),
                            ),
                            _capsuleTab(
                              context,
                              localizations.forumPost,
                              _forumSubTab == 1,
                              () => _selectForumSubTab(1),
                              radius: const BorderRadius.horizontal(
                                right: Radius.circular(17),
                              ),
                            ),
                          ],
                        ),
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

  /// 两个顶层标签，但下面的内容仍有三页。
  ///
  /// 首页用 TabBarView 共享一个 TabController；收藏页为了保留
  /// “论坛 / 帖子”第三页的左右滑动，不能改成两页 TabBarView。
  /// 因此顶部指示条直接跟随 PageController.page：
  /// 0..1 驱动小说收藏 -> 论坛收藏，1..2 仍停论坛收藏。
  Widget _buildCollectionTopTabs(
    BuildContext context,
    AppLocalizations localizations,
  ) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.titleSmall ?? const TextStyle();
    final textScaler = MediaQuery.textScalerOf(context);
    final novelLabel = localizations.novelFavorites;
    final forumLabel = localizations.forumFavorites;

    double labelWidth(String text) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: labelStyle),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
      )..layout();
      return painter.width;
    }

    const horizontalPadding = 16.0;
    final novelWidth = labelWidth(novelLabel);
    final forumWidth = labelWidth(forumLabel);
    final novelTabWidth = novelWidth + horizontalPadding * 2;
    final forumTabWidth = forumWidth + horizontalPadding * 2;
    final totalWidth = novelTabWidth + forumTabWidth;
    final novelCenter = novelTabWidth / 2;
    final forumCenter = novelTabWidth + forumTabWidth / 2;
    final novelIndicatorLeft = novelCenter - novelWidth / 2;
    final novelIndicatorRight = novelCenter + novelWidth / 2;
    final forumIndicatorLeft = forumCenter - forumWidth / 2;
    final forumIndicatorRight = forumCenter + forumWidth / 2;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: totalWidth,
        height: 48,
        child: AnimatedBuilder(
          animation: _pageController,
          builder: (context, _) {
            final double page = _pageController.hasClients
                ? (_pageController.page ?? _pageIndex.toDouble())
                : _pageIndex.toDouble();
            final progress = page.clamp(0.0, 1.0).toDouble();
            final novelColor = Color.lerp(
              theme.colorScheme.onSurfaceVariant,
              theme.colorScheme.primary,
              1 - progress,
            );
            final forumColor = Color.lerp(
              theme.colorScheme.onSurfaceVariant,
              theme.colorScheme.primary,
              progress,
            );
            // 和首页 M3 TabBar 的 elastic indicator 一样：左右边界分别用
            // 加速/减速曲线移动，滑动中段会自然拉长，结束时收回标签宽度。
            final leftFraction =
                1 - math.cos((progress * math.pi) / 2);
            final rightFraction = math.sin((progress * math.pi) / 2);
            final indicatorLeft = novelIndicatorLeft +
                (forumIndicatorLeft - novelIndicatorLeft) * leftFraction;
            final indicatorRight = novelIndicatorRight +
                (forumIndicatorRight - novelIndicatorRight) * rightFraction;
            final indicatorWidth = indicatorRight - indicatorLeft;
            return Stack(
              children: [
                Row(
                  children: [
                    _buildTopTabButton(
                      label: novelLabel,
                      width: novelTabWidth,
                      color: novelColor,
                      onTap: () => _selectTopTab(0),
                    ),
                    _buildTopTabButton(
                      label: forumLabel,
                      width: forumTabWidth,
                      color: forumColor,
                      onTap: () => _selectTopTab(1),
                    ),
                  ],
                ),
                Positioned(
                  left: indicatorLeft,
                  bottom: 0,
                  width: indicatorWidth,
                  height: 3,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      // 首页 TabBar 的默认指示条只有上方两个角是圆角；
                      // 高度 3 时上方半径 3，下方为直角。
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(3),
                        topRight: Radius.circular(3),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildTopTabButton({
    required String label,
    required double width,
    required Color? color,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return SizedBox(
      width: width,
      height: 48,
      child: InkWell(
        onTap: onTap,
        child: Center(
          child: Text(
            label,
            style: theme.textTheme.titleSmall?.copyWith(color: color),
          ),
        ),
      ),
    );
  }

  Widget _capsuleTab(
    BuildContext context,
    String label,
    bool selected,
    VoidCallback onTap, {
    BorderRadius? radius,
  }) {
    final theme = Theme.of(context);
    return Material(
      color: selected ? theme.colorScheme.primary : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        customBorder: RoundedRectangleBorder(
          borderRadius: radius ?? BorderRadius.circular(17),
        ),
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          child: Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: selected
                  ? theme.colorScheme.onPrimary
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }

  /// Displays the error while still allowing the user to pull down to refresh.
  /// Without this, a failed load would leave the screen with no way to retry
  /// except by switching tabs or restarting the app.
  Widget buildErrorBody(
    BuildContext context,
    FavoritesScreenErrorState state,
  ) {
    final bloc = context.read<FavoritesScreenBloc>();
    return EasyRefresh(
      controller: _easyRefreshController,
      header: classicHeader(context),
      onRefresh: () {
        bloc.add(FavoritesScreenRefreshed());
      },
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Container(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: ErrorMessage(failure: state.failure),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildLoadingBody(BuildContext context) {
    return const Center(child: AppLoadingIndicator());
  }

  Widget _buildHeader(BuildContext context, AppLocalizations localizations) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            Expanded(
              child: Text(
                localizations.favorites,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            const SyncStatusIcon(),
            IconButton(
              tooltip: localizations.history,
              onPressed: () => _openHistory(context),
              icon: const Icon(Icons.history_rounded),
            ),
            IconButton(
              tooltip: localizations.download,
              onPressed: () => context.push(RoutePath.downloads),
              icon: const Icon(Icons.download_rounded),
            ),
            if (_pageIndex == 0)
              IconButton(
                tooltip: localizations.searchHint,
                onPressed: () => _openSearch(context),
                icon: const Icon(Icons.search_rounded),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openSearch(BuildContext context) async {
    final request = await context.push<SearchRequest>(
      RoutePath.searchInput,
      extra: {'popWithResult': true},
    );
    if (request == null || !context.mounted) {
      return;
    }
    context
        .read<FavoritesScreenBloc>()
        .add(FavoritesScreenSearched(keyword: request.keyword));
  }

  Widget buildBody(BuildContext context, FavoritesScreenLoadedState state) {
    return _buildList(context, state, _visibleNovels(state.arranged));
  }

  Widget _buildList(
    BuildContext context,
    FavoritesScreenLoadedState state,
    List<Novel> novels,
  ) {
    final localizations = context.localizations();
    return EasyRefresh(
      controller: _easyRefreshController,
      header: classicHeader(context),
      onRefresh: () {
        context.read<FavoritesScreenBloc>().add(FavoritesScreenRefreshed());
      },
      child: novels.isNotEmpty
          ? LayoutBuilder(
              builder: (context, constraints) => GridView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(10),
              itemCount: novels.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                // 与首页搜索结果保持完全一致：用窗口宽度算列数，
                // 否则收藏页受外层约束影响会变成 1 列（卡片被放大）。
                crossAxisCount: listGridColumns(
                  MediaQuery.sizeOf(context).width,
                ),
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                mainAxisExtent: 120,
              ),
              itemBuilder: (context, index) {
                final n = novels[index];
                return NovelSummaryCard(
                  title: n.title,
                  lvLimit: n.lvLimit,
                  coverImage: n.coverImg,
                  author: n.author,
                  meta: n.lastUpdated,
                  updatedAt: n.lastUpdatedTime ?? '',
                  // 与首页搜索结果保持一致：标题固定一行 + 省略号。
                  titleMaxLines: 1,
                  isCollected: true,
                  onCollectPressed: () => _removeNovel(context, n),
                  onTap: () => _navigateToNovelDetailScreen(context, n),
                );
              },
            ),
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

  Future<void> _removeNovel(BuildContext context, Novel novel) async {
    if (_removingNovelIds.contains(novel.id)) {
      return;
    }
    final localizations = context.localizations();
    final bloc = context.read<FavoritesScreenBloc>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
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
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    _removingNovelIds.add(novel.id);
    try {
      final ok = await CollectionStore.instance.remove(novel.id);
      if (!mounted) {
        return;
      }
      if (!ok) {
        localizations.operationFailed.toast();
        return;
      }
      bloc.add(FavoritesScreenNovelRemoved(novel.id));
    } catch (_) {
      if (mounted) {
        localizations.operationFailed.toast();
      }
    } finally {
      _removingNovelIds.remove(novel.id);
    }
  }

  Future<void> _navigateToNovelDetailScreen(
    BuildContext context,
    Novel n,
  ) async {
    final bool? needRefresh = await context.push(
      RoutePath.novel,
      extra: {'novelId': n.id},
    );
    if (needRefresh == null || needRefresh == false) {
      return;
    }
    await _easyRefreshController.callRefresh();
  }
}

import 'dart:async';
import 'dart:math' as math;

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/bloc/global/user/user_state.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_bloc.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_event.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_state.dart';
import 'package:masiro/data/repository/collection_store.dart';
import 'package:masiro/data/repository/favorites_repository.dart';
import 'package:masiro/data/repository/model/favorites_order.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/data/repository/model/search_request.dart';
import 'package:masiro/data/repository/novel_blacklist_store.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/favorites_revisit_notifier.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/scroll_reset_notifier.dart';
import 'package:masiro/misc/share.dart';
import 'package:masiro/misc/step_scroll.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/screens/favorites/favorite_novel_item.dart';
import 'package:masiro/ui/screens/favorites/favorites_filter_options.dart';
import 'package:masiro/ui/screens/favorites/forum_collection_view.dart';
import 'package:masiro/ui/screens/search/novel_filter_labels.dart';
import 'package:masiro/ui/screens/search/search_filter_sheet.dart';
import 'package:masiro/ui/widgets/cached_content_notice.dart';
import 'package:masiro/ui/widgets/error_message.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
import 'package:masiro/ui/widgets/message.dart';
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

  /// 多选中的小说；非空即处于多选状态。
  final Set<int> _selectedIds = <int>{};
  bool _removingSelected = false;

  bool get _selecting => _selectedIds.isNotEmpty;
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
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_removingSelected) {
          setState(_selectedIds.clear);
        }
      },
      child: Material(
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
                if (_selecting)
                  _buildSelectionBar(localizations)
                else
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
                        _selectedIds.clear();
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
                        selectedIds:
                            _pageIndex == 1 ? _selectedIds : const {},
                        onToggleSelected: _toggleSelected,
                      ),
                      ForumCollectionView(
                        key: _forumPostKey,
                        subTab: 1,
                        onCountChanged: (count) => _setForumCount(1, count),
                        selectedIds:
                            _pageIndex == 2 ? _selectedIds : const {},
                        onToggleSelected: _toggleSelected,
                      ),
                    ],
                  ),
                ),
              ],
            ),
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

  Future<IndicatorResult> _refreshNovels(FavoritesScreenBloc bloc) async =>
      await bloc.refresh() ? IndicatorResult.success : IndicatorResult.fail;

  /// 打开与搜索相同的面板：排序、已读与其它条件都在这里，全部在本机处理。
  Future<void> _openFilter() async {
    final state = _favoritesBloc?.state;
    if (state is! FavoritesScreenLoadedState) {
      return;
    }
    final filter = await SearchFilterSheet.show(
      context,
      state.panelFilter,
      options: _filterOptions(state),
    );
    if (filter != null && mounted) {
      _applyFilter(filter);
    }
  }

  NovelFilterOptions _filterOptions(FavoritesScreenLoadedState state) =>
      favoritesFilterOptions(
        context.localizations(),
        _visibleNovels(state.novels),
      );

  void _applyFilter(NovelFilter filter) {
    _favoritesBloc
      ?..add(
        FavoritesScreenOrderChanged(
          sort: FavoritesSort.fromName(filter.order),
          filter: FavoritesFilter.fromRead(filter.read),
        ),
      )
      ..add(
        FavoritesScreenNovelFilterChanged(
          filter.copyWith(clearOrder: true, clearRead: true),
        ),
      );
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  /// 正在生效的筛选条件；点叉去掉一项。
  Widget _buildActiveFilters(
    FavoritesScreenLoadedState state,
    AppLocalizations localizations,
  ) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final item in activeNovelFilters(
            localizations,
            state.panelFilter,
            _filterOptions(state),
          ))
            // 排序总有一项生效，不当作筛选条件列出。
            if (item.without.order != null)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Center(
                  child: InputChip(
                    label: Text(ZhConversion.convert(item.label)),
                    onPressed: _openFilter,
                    onDeleted: () => _applyFilter(item.without),
                  ),
                ),
              ),
          Center(
            child: TextButton(
              onPressed: () => _applyFilter(NovelFilter(order: state.sort.name)),
              child: Text(localizations.reset),
            ),
          ),
        ],
      ),
    );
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

  bool _isFiltering(FavoritesScreenLoadedState state) =>
      !state.novelFilter.isEmpty || state.filter != FavoritesFilter.all;

  /// 小说收藏右侧：总数、显示方式、筛选与排序。
  Widget _buildNovelTools(AppLocalizations localizations) {
    return BlocBuilder<FavoritesScreenBloc, FavoritesScreenState>(
      builder: (context, state) {
        if (state is! FavoritesScreenLoadedState) {
          return const SizedBox.shrink();
        }
        final total = _visibleNovels(state.novels).length;
        final shown = _visibleNovels(state.arranged).length;
        final filtering = _isFiltering(state);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildCount(
              context,
              filtering
                  ? '$shown / $total'
                  : localizations.favoritesCount(total),
            ),
            _buildViewMenu(context, state, localizations),
            IconButton(
              tooltip: localizations.filterOptions,
              onPressed: _openFilter,
              icon: Icon(
                filtering
                    ? Icons.filter_list_off_rounded
                    : Icons.filter_list_rounded,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildViewMenu(
    BuildContext context,
    FavoritesScreenLoadedState state,
    AppLocalizations localizations,
  ) {
    final bloc = context.read<FavoritesScreenBloc>();
    IconData iconOf(FavoritesView view) => switch (view) {
          FavoritesView.card => Icons.view_agenda_outlined,
          FavoritesView.list => Icons.view_list_rounded,
          FavoritesView.grid => Icons.grid_view_rounded,
        };
    return PopupMenuButton<FavoritesView>(
      tooltip: localizations.favoritesView,
      icon: Icon(iconOf(state.view)),
      initialValue: state.view,
      onSelected: (view) => bloc.add(FavoritesScreenOrderChanged(view: view)),
      itemBuilder: (context) => [
        for (final view in FavoritesView.values)
          PopupMenuItem(
            value: view,
            child: Row(
              children: [
                Icon(iconOf(view)),
                const SizedBox(width: 12),
                Text(
                  switch (view) {
                    FavoritesView.card => localizations.favoritesViewCard,
                    FavoritesView.list => localizations.favoritesViewList,
                    FavoritesView.grid => localizations.favoritesViewGrid,
                  },
                ),
              ],
            ),
          ),
      ],
    );
  }

  void _toggleSelected(int novelId) {
    if (_removingSelected) {
      return;
    }
    setState(() {
      if (!_selectedIds.remove(novelId)) {
        _selectedIds.add(novelId);
      }
    });
  }

  /// 论坛 / 帖子收藏页；小说页返回 `null`。
  ForumCollectionViewState? _forumViewOf(int pageIndex) => switch (pageIndex) {
        1 => _forumForumKey.currentState,
        2 => _forumPostKey.currentState,
        _ => null,
      };

  /// 当前页能看到的全部条目，用于全选。
  Iterable<int> _shownIds() {
    if (_pageIndex > 0) {
      return _forumViewOf(_pageIndex)?.itemIds ?? const [];
    }
    final state = _favoritesBloc?.state;
    return state is FavoritesScreenLoadedState
        ? _visibleNovels(state.arranged).map((novel) => novel.id)
        : const [];
  }

  Future<bool> _removeOne(int pageIndex, int id) async {
    if (pageIndex > 0) {
      return await _forumViewOf(pageIndex)?.removeItem(id) ?? false;
    }
    final ok = await CollectionStore.instance.remove(id);
    if (ok) {
      _favoritesBloc?.add(FavoritesScreenNovelRemoved(id));
    }
    return ok;
  }

  /// 多选时代替标题栏：已选数量、全选、取消收藏。
  Widget _buildSelectionBar(AppLocalizations localizations) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            IconButton(
              tooltip: localizations.cancel,
              onPressed: _removingSelected
                  ? null
                  : () => setState(_selectedIds.clear),
              icon: const Icon(Icons.close_rounded),
            ),
            Expanded(
              child: Text(
                localizations.selectionCount('${_selectedIds.length}'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              tooltip: localizations.selectAll,
              onPressed: _removingSelected
                  ? null
                  : () => setState(
                        () => _selectedIds.addAll(_shownIds()),
                      ),
              icon: const Icon(Icons.select_all_rounded),
            ),
            IconButton(
              tooltip: localizations.share,
              onPressed: _removingSelected ? null : _shareSelected,
              icon: const Icon(Icons.share_outlined),
            ),
            if (_removingSelected)
              const SizedBox.square(
                dimension: 48,
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: AppLoadingIndicator(strokeWidth: 2.4),
                ),
              )
            else
              IconButton(
                tooltip: localizations.uncollect,
                onPressed: _removeSelected,
                icon: const Icon(Icons.bookmark_remove_outlined),
              ),
          ],
        ),
      ),
    );
  }

  /// 按列表顺序分享选中的条目。
  Future<void> _shareSelected() {
    final items = _pageIndex > 0
        ? _forumViewOf(_pageIndex)?.shareItemsOf(_selectedIds) ?? const []
        : _selectedNovelLinks();
    return shareItems(items, copiedMessage: context.localizations().copied);
  }

  List<({String title, String link})> _selectedNovelLinks() {
    final state = _favoritesBloc?.state;
    if (state is! FavoritesScreenLoadedState) {
      return const [];
    }
    return [
      for (final novel in _visibleNovels(state.arranged))
        if (_selectedIds.contains(novel.id))
          (title: novel.title, link: novelShareLink(novel.id)),
    ];
  }

  /// 逐个取消收藏；失败的保留选中，方便重试。
  Future<void> _removeSelected() async {
    final localizations = context.localizations();
    final ids = _selectedIds.toList();
    // 途中切到别的分页时，仍处理原来那一页的条目。
    final pageIndex = _pageIndex;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(localizations.uncollect),
        content: Text(localizations.uncollectSelectedConfirm('${ids.length}')),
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
    setState(() => _removingSelected = true);
    var failed = 0;
    for (final id in ids) {
      var ok = false;
      try {
        ok = await _removeOne(pageIndex, id);
      } catch (error) {
        getIt<Logger>().w('uncollect page=$pageIndex id=$id failed: $error');
      }
      if (!mounted) {
        return;
      }
      if (ok) {
        setState(() => _selectedIds.remove(id));
      } else {
        failed++;
      }
    }
    setState(() => _removingSelected = false);
    if (failed > 0) {
      localizations.uncollectSelectedPartial('$failed').toast();
    }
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
      onRefresh: () => _refreshNovels(bloc),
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
      extra: {
        'popWithResult': true,
        if (_favoritesBloc?.state case final FavoritesScreenLoadedState state)
          'filterOptions': _filterOptions(state),
      },
    );
    if (request == null || !context.mounted) {
      return;
    }
    context
        .read<FavoritesScreenBloc>()
        .add(FavoritesScreenSearched(keyword: request.keyword));
  }

  Widget buildBody(BuildContext context, FavoritesScreenLoadedState state) {
    final list = _buildList(context, state, _visibleNovels(state.arranged));
    return Column(
      children: [
        if (state.staleFailure case final failure?)
          CachedContentNotice(
            failure: failure,
            onRetry: _easyRefreshController.callRefresh,
          ),
        if (_isFiltering(state))
          _buildActiveFilters(state, context.localizations()),
        Expanded(child: list),
      ],
    );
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
      onRefresh: () => _refreshNovels(context.read<FavoritesScreenBloc>()),
      child: novels.isNotEmpty
          ? StepPrebuild(
              builder: (context, cacheExtent) => GridView.builder(
                controller: _scrollController,
                cacheExtent: cacheExtent,
                padding: const EdgeInsets.all(10),
                itemCount: novels.length,
                // 与首页搜索结果保持完全一致：用窗口宽度算列数，
                // 否则收藏页受外层约束影响会变成 1 列（卡片被放大）。
                gridDelegate: favoritesGridDelegate(
                  state.view,
                  MediaQuery.sizeOf(context).width,
                  MediaQuery.textScalerOf(context),
                ),
                itemBuilder: (context, index) {
                  final n = novels[index];
                  return FavoriteNovelItem(
                    novel: n,
                    view: state.view,
                    selecting: _selecting,
                    selected: _selectedIds.contains(n.id),
                    onRemove: () => _removeNovel(context, n),
                    onLongPress: () => _toggleSelected(n.id),
                    onTap: () => _selecting
                        ? _toggleSelected(n.id)
                        : _navigateToNovelDetailScreen(context, n),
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

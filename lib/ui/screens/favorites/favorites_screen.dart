import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/bloc/global/user/user_state.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_bloc.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_event.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_state.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/model/search_request.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/responsive.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/scroll_reset_notifier.dart';
import 'package:masiro/ui/screens/favorites/forum_collection_view.dart';
import 'package:masiro/ui/widgets/error_message.dart';
import 'package:masiro/ui/widgets/message.dart';
import 'package:masiro/ui/widgets/novel_summary_card.dart';
import 'package:masiro/ui/widgets/sync_status_icon.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  late final EasyRefreshController _easyRefreshController;
  final _scrollController = ScrollController();
  final _forumKey = GlobalKey<ForumCollectionViewState>();
  int _topTab = 0;
  int _forumSubTab = 0;

  @override
  void initState() {
    super.initState();
    _easyRefreshController = EasyRefreshController();
    ScrollResetNotifier.instance.register('favorites', _onDoubleTap);
  }

  /// 双击收藏 tab：不在顶部回顶部，已在顶部刷新。
  void _onDoubleTap() {
    if (_topTab == 1) {
      _forumKey.currentState?.onDoubleTap();
      return;
    }
    if (_scrollController.hasClients && _scrollController.offset > 0) {
      _scrollController.animateTo(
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
    _scrollController.dispose();
    _easyRefreshController.dispose();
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
                  child: _topTab == 0
                      ? BlocBuilder<FavoritesScreenBloc, FavoritesScreenState>(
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
                        )
                      : ForumCollectionView(
                          key: _forumKey,
                          subTab: _forumSubTab,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _selectTopTab(int index) {
    if (_topTab == index) {
      return;
    }
    setState(() => _topTab = index);
  }

  void _selectForumSubTab(int index) {
    if (_forumSubTab == index) {
      return;
    }
    setState(() => _forumSubTab = index);
  }

  Widget _buildCollectionTabs(
    BuildContext context,
    AppLocalizations localizations,
  ) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 12, 4),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildTopTab(
                    localizations.novelFavorites,
                    _topTab == 0,
                    () => _selectTopTab(0),
                  ),
                  _buildTopTab(
                    localizations.forumFavorites,
                    _topTab == 1,
                    () => _selectTopTab(1),
                  ),
                ],
              ),
            ),
          ),
          if (_topTab == 1)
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
    );
  }

  Widget _buildTopTab(String label, bool selected, VoidCallback onTap) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: theme.textTheme.titleSmall?.copyWith(
                color: selected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Container(
              height: 2,
              width: 28,
              decoration: BoxDecoration(
                color: selected
                    ? theme.colorScheme.primary
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ],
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
    return const Center(child: CircularProgressIndicator());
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
              tooltip: localizations.download,
              onPressed: () => context.push(RoutePath.downloads),
              icon: const Icon(Icons.download_rounded),
            ),
            if (_topTab == 0)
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
    final novels = state.novels;
    return _buildList(context, state, novels);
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

import 'dart:async';

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_bloc.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_event.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_state.dart';
import 'package:masiro/data/repository/model/favorites_order.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/data/repository/model/search_request.dart';
import 'package:masiro/data/repository/novel_blacklist_store.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/open_novel.dart';
import 'package:masiro/misc/responsive.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/screens/favorites/favorites_filter_options.dart';
import 'package:masiro/ui/screens/search/novel_filter_labels.dart';
import 'package:masiro/ui/screens/search/search_bar_filters.dart';
import 'package:masiro/ui/screens/search/search_filter_sheet.dart';
import 'package:masiro/ui/widgets/error_message.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
import 'package:masiro/ui/widgets/novel_summary_card.dart';

/// 收藏页搜索结果：直接展示筛选后的收藏，避免闪回收藏列表。
class FavoritesSearchScreen extends StatefulWidget {
  const FavoritesSearchScreen({
    super.key,
    required this.keyword,
    this.filter = NovelFilter.none,
    this.filterOptions,
  });

  final String keyword;
  final NovelFilter filter;

  /// 全部收藏的筛选选项；null 时只用搜索结果里的。
  final NovelFilterOptions? filterOptions;

  @override
  State<FavoritesSearchScreen> createState() => _FavoritesSearchScreenState();
}

class _FavoritesSearchScreenState extends State<FavoritesSearchScreen> {
  late String _keyword = widget.keyword;
  late NovelFilter _filter = widget.filter;
  late final FavoritesScreenBloc _bloc;

  @override
  void initState() {
    super.initState();
    _bloc = FavoritesScreenBloc()
      ..add(FavoritesScreenSearched(keyword: _keyword, filter: _filter));
  }

  @override
  void dispose() {
    unawaited(_bloc.close());
    super.dispose();
  }

  /// 点搜索框带着当前关键词回到输入页，提交后在本页重新搜索。
  Future<void> _searchAgain(BuildContext context) async {
    final request = await context.push<SearchRequest>(
      RoutePath.searchInput,
      extra: {
        'editing': true,
        'keyword': _keyword,
        'filter': _filter,
        'filterOptions': _filterOptions(_bloc.state),
      },
    );
    if (request == null || !mounted) {
      return;
    }
    _search(request.keyword, request.filter);
  }

  void _search(String keyword, NovelFilter filter) {
    setState(() {
      _keyword = keyword;
      _filter = filter;
    });
    _bloc.add(FavoritesScreenSearched(keyword: keyword, filter: filter));
  }

  Future<void> _pickFilter() async {
    final filter = await SearchFilterSheet.show(
      context,
      _filter,
      options: _filterOptions(_bloc.state),
    );
    if (filter != null && mounted) {
      setState(() => _filter = filter);
      _bloc.add(FavoritesScreenNovelFilterChanged(filter));
    }
  }

  NovelFilterOptions _filterOptions(FavoritesScreenState state) =>
      widget.filterOptions ??
      favoritesFilterOptions(
        context.localizations(),
        state is FavoritesScreenLoadedState ? state.novels : const [],
      );

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
          child: Material(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _searchAgain(context),
              child: SizedBox(
                height: 48,
                child: Row(
                  children: [
                    const SizedBox(width: 16),
                    const Icon(Icons.search),
                    const SizedBox(width: 12),
                    Expanded(
                      child: BlocBuilder<FavoritesScreenBloc,
                          FavoritesScreenState>(
                        bloc: _bloc,
                        builder: (context, state) => SearchBarFilters(
                          text: _keyword.isEmpty
                              ? localizations.searchHint
                              : _keyword,
                          textStyle: Theme.of(context).textTheme.bodyLarge,
                          labels: [
                            for (final item in activeNovelFilters(
                              localizations,
                              _filter,
                              _filterOptions(state),
                            ))
                              item.label,
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: localizations.filterOptions,
                      onPressed: _pickFilter,
                      icon: Icon(
                        _filter.isEmpty
                            ? Icons.filter_list_rounded
                            : Icons.filter_list_off_rounded,
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      body: BlocProvider<FavoritesScreenBloc>.value(
        value: _bloc,
        child: BlocBuilder<FavoritesScreenBloc, FavoritesScreenState>(
          builder: (context, state) {
            switch (state) {
              case FavoritesScreenInitialState():
                return const Center(child: AppLoadingIndicator());
              case FavoritesScreenErrorState():
                return ErrorMessage(failure: state.failure);
              case FavoritesScreenLoadedState():
                return _buildList(
                  context,
                  arrangeFavorites(
                    state.matching,
                    readAt: state.readAt,
                    // 没选排序时保持搜索结果的顺序。
                    sort: _filter.order == null
                        ? FavoritesSort.site
                        : FavoritesSort.fromName(_filter.order),
                    filter: FavoritesFilter.fromRead(_filter.read),
                  ),
                );
            }
          },
        ),
      ),
    );
  }

  Widget _buildList(BuildContext context, List<Novel> novels) {
    novels = novels
        .where((novel) => !NovelBlacklistStore.instance.contains(novel.id))
        .toList();
    if (novels.isEmpty) {
      return Center(child: Text(context.localizations().noContentMessage));
    }
    // 与首页搜索结果保持一致的网格：同样的列数、卡片高度与单行标题。
    return EasyRefresh(
      onRefresh: () async {},
      child: GridView.builder(
        padding: const EdgeInsets.all(10),
        itemCount: novels.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: listGridColumns(MediaQuery.sizeOf(context).width),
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
            titleMaxLines: 1,
            onTap: () => openFavoriteNovel(context, n),
          );
        },
      ),
    );
  }
}

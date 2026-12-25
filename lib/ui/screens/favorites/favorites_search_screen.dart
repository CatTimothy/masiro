import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_bloc.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_event.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_state.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/novel_blacklist_store.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/responsive.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/widgets/error_message.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
import 'package:masiro/ui/widgets/novel_summary_card.dart';

/// 收藏页搜索结果：直接展示筛选后的收藏，避免闪回收藏列表。
class FavoritesSearchScreen extends StatelessWidget {
  const FavoritesSearchScreen({super.key, required this.keyword});

  final String keyword;

  /// 点搜索框回到搜索输入页（带筛选），提交后替换本页。
  Future<void> _searchAgain(BuildContext context) async {
    await context.push(
      RoutePath.searchInput,
      extra: {'popWithResult': true},
    );
  }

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
                      child: Text(
                        keyword.isEmpty ? localizations.searchHint : keyword,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ),
                    const Icon(Icons.filter_list_rounded),
                    const SizedBox(width: 16),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      body: BlocProvider<FavoritesScreenBloc>(
        create: (_) => FavoritesScreenBloc()
          ..add(FavoritesScreenSearched(keyword: keyword)),
        child: BlocBuilder<FavoritesScreenBloc, FavoritesScreenState>(
          builder: (context, state) {
            switch (state) {
              case FavoritesScreenInitialState():
                return const Center(child: AppLoadingIndicator());
              case FavoritesScreenErrorState():
                return ErrorMessage(failure: state.failure);
              case FavoritesScreenLoadedState():
                return _buildList(context, state.novels);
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
            onTap: () => context.push('/novel', extra: {'novelId': n.id}),
          );
        },
      ),
    );
  }
}

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/screen/home/home_screen_bloc.dart';
import 'package:masiro/bloc/screen/home/home_screen_event.dart';
import 'package:masiro/bloc/screen/home/home_screen_state.dart';
import 'package:masiro/data/network/home_sections_parser.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/data/repository/model/search_request.dart';
import 'package:masiro/data/network/response/recent_updates_response.dart';
import 'package:masiro/data/repository/model/search_request.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/time_ago.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:masiro/ui/widgets/error_message.dart';

/// 首页：最近更新列表，右上角可进入搜索。
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      child: SafeArea(
        child: BlocProvider<HomeScreenBloc>(
          create: (_) => HomeScreenBloc()..add(HomeScreenRequested()),
          child: BlocBuilder<HomeScreenBloc, HomeScreenState>(
            builder: (context, state) => _buildBody(context, state),
          ),
        ),
      ),
    );
  }

  Future<void> _openSearch(BuildContext context) async {
    final request = await context.push<SearchRequest>(RoutePath.searchInput);
    if (request == null || !context.mounted) {
      return;
    }
    await context.push(
      RoutePath.search,
      extra: {'keyword': request.keyword, 'filter': request.filter},
    );
  }

  Widget _buildBody(BuildContext context, HomeScreenState state) {
    final localizations = context.localizations();
    final bloc = context.read<HomeScreenBloc>();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  localizations.lastUpdated,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              if (state is HomeScreenLoadedState && state.groups.length > 1)
                SegmentedButton<int>(
                  segments: [
                    ButtonSegment(
                      value: 0,
                      label: Text(localizations.translatedWork),
                    ),
                    ButtonSegment(
                      value: 1,
                      label: Text(localizations.originalBook),
                    ),
                  ],
                  selected: {state.tabIndex},
                  showSelectedIcon: false,
                  onSelectionChanged: (values) => bloc.add(
                    HomeScreenTabChanged(tabIndex: values.first),
                  ),
                ),
              IconButton(
                tooltip: localizations.searchHint,
                onPressed: () => _openSearch(context),
                icon: const Icon(Icons.search_rounded),
              ),
            ],
          ),
        ),
        Expanded(
          child: switch (state) {
            HomeScreenInitialState() =>
              const Center(child: CircularProgressIndicator()),
            HomeScreenErrorState() => ErrorMessage(failure: state.failure),
            HomeScreenLoadedState() => EasyRefresh(
                header: classicHeader(context),
                onRefresh: () async {
                  bloc.add(HomeScreenRefreshed());
                },
                child: state.items.isEmpty
                    ? ListView(
                        children: [
                          SizedBox(
                            height: 300,
                            child: Center(
                              child: Text(localizations.noContentMessage),
                            ),
                          ),
                        ],
                      )
                    : _HomeContent(
                        items: state.items,
                        sections: state.sections,
                        tabIndex: state.tabIndex,
                      ),
              ),
          },
        ),
      ],
    );
  }
}

/// 3 列网格里的更新卡片：封面 + 章节 + 相对时间。
class _UpdateTile extends StatelessWidget {
  const _UpdateTile({required this.item});

  final RecentUpdateItem item;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => context.push(
        RoutePath.novel,
        extra: {'novelId': item.novelId},
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox.expand(
                child: CachedImage(
                  url: item.coverImage.toUrl(),
                  width: double.infinity,
                  height: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.chapterContent,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall,
          ),
          const SizedBox(height: 2),
          Text(
            timeAgo(item.updatedAt),
            style: textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}

/// 首页内容：3 列更新网格 + 公告 + 小说推荐 + 论坛推荐。
class _HomeContent extends StatelessWidget {
  const _HomeContent({
    required this.items,
    required this.sections,
    required this.tabIndex,
  });

  final List<RecentUpdateItem> items;
  final HomeSections sections;
  final int tabIndex;

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(12),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 0.62,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) => _UpdateTile(item: items[index]),
              childCount: items.length,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: OutlinedButton(
              onPressed: () => context.push(
                RoutePath.search,
                extra: {
                  'keyword': '',
                  'filter': NovelFilter(original: tabIndex == 1),
                },
              ),
              child: Text(localizations.seeMore),
            ),
          ),
        ),
        if (sections.announcements.isNotEmpty)
          SliverToBoxAdapter(
            child: _SectionBlock(
              title: localizations.announcement,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final item in sections.announcements.take(5))
                    InkWell(
                      onTap: () => context.push(
                        RoutePath.webView,
                        extra: {
                          'url': 'https://masiro.me${item.url}',
                          'title': localizations.announcement,
                        },
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (sections.recommendations.isNotEmpty)
          SliverToBoxAdapter(
            child: _SectionBlock(
              title: localizations.novelRecommendation,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final item in sections.recommendations.take(4))
                    InkWell(
                      onTap: () => context.push(
                        RoutePath.webView,
                        extra: {
                          'url': 'https://masiro.me${item.url}',
                          'title': item.title,
                        },
                      ),
                      child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          if (item.brief.isNotEmpty)
                            Text(
                              item.brief,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
      ],
    );
  }
}

class _SectionBlock extends StatelessWidget {
  const _SectionBlock({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

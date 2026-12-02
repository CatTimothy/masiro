import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/screen/home/home_screen_bloc.dart';
import 'package:masiro/bloc/screen/home/home_screen_event.dart';
import 'package:masiro/bloc/screen/home/home_screen_state.dart';
import 'package:masiro/data/network/response/recent_updates_response.dart';
import 'package:masiro/data/repository/model/search_request.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/router.dart';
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
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: state.items.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 8),
                        itemBuilder: (context, index) =>
                            _RecentUpdateTile(item: state.items[index]),
                      ),
              ),
          },
        ),
      ],
    );
  }
}

class _RecentUpdateTile extends StatelessWidget {
  const _RecentUpdateTile({required this.item});

  final RecentUpdateItem item;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme();

    return Card(
      clipBehavior: Clip.hardEdge,
      child: InkWell(
        onTap: () => context.push(
          RoutePath.novel,
          extra: {'novelId': item.novelId},
        ),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 56,
                  height: 80,
                  child: CachedImage(
                    url: item.coverImage.toUrl(),
                    width: 56,
                    height: 80,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.chapterContent,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: colorScheme.primary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.updatedAt,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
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

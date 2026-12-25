import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/screen/search/search_screen_bloc.dart';
import 'package:masiro/bloc/screen/search/search_screen_event.dart';
import 'package:masiro/bloc/screen/search/search_screen_state.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/data/repository/model/search_request.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/screens/search/search_bar_filters.dart';
import 'package:masiro/ui/screens/search/search_filter_sheet.dart';

/// 首页顶部的「假搜索框」：点击进入全屏输入页，右侧按钮打开筛选面板。
///
/// 不用 `SearchBar`/`SearchAnchor`，避免它在宽屏下把搜索视图停靠成半屏。
class SearchTopBar extends StatelessWidget {
  const SearchTopBar({super.key, this.keyword = ''});

  /// 当前搜索关键词，空时显示提示文案。
  final String keyword;

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final bloc = context.read<SearchScreenBloc>();
    final colorScheme = context.colorScheme();
    final textTheme = context.textTheme();
    final state = bloc.state;
    final activeCount =
        state is SearchScreenLoadedState ? state.filter.activeCount : 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
      child: Material(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () async {
            final request = await context.push<SearchRequest>(
              RoutePath.searchInput,
            );
            if (request != null) {
              bloc.add(
                SearchScreenSearched(
                  keyword: request.keyword,
                  filter: request.filter,
                ),
              );
            }
          },
          child: SizedBox(
            height: 48,
            child: Row(
              children: [
                const SizedBox(width: 16),
                const Icon(Icons.search),
                const SizedBox(width: 12),
                Expanded(
                  child: SearchBarFilters(
                    text: keyword.isEmpty ? localizations.searchHint : keyword,
                    textStyle: textTheme.bodyLarge,
                    labels: state is SearchScreenLoadedState
                        ? _filterLabels(context, state)
                        : const [],
                  ),
                ),
                IconButton(
                  icon: Icon(
                    activeCount > 0
                        ? Icons.filter_list_off_rounded
                        : Icons.filter_list_rounded,
                  ),
                  tooltip: localizations.filterOptions,
                  onPressed: () => _pickFilter(context, bloc),
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 已选筛选项的名称；名称还没加载到的取值先不显示。
  List<String> _filterLabels(
    BuildContext context,
    SearchScreenLoadedState state,
  ) {
    final localizations = context.localizations();
    final filter = state.filter;
    final options = state.filterOptions;
    return [
      if (filter.original case final original?)
        original ? localizations.originalBook : localizations.translatedWork,
      for (final option in options.statuses)
        if (option.value == filter.status) option.label,
      for (final option in options.orders)
        if (option.value == filter.order) option.label,
      for (final tag in options.tags)
        if (filter.tags.contains(tag.id)) tag.name,
    ];
  }

  /// 弹出筛选面板，选中后用同一关键词重新搜索。
  Future<void> _pickFilter(BuildContext context, SearchScreenBloc bloc) async {
    final state = bloc.state;
    final current =
        state is SearchScreenLoadedState ? state.filter : NovelFilter.none;
    final keyword = state is SearchScreenLoadedState ? state.keyword : '';

    final selected = await SearchFilterSheet.show(context, current);
    if (selected == null) {
      return;
    }
    bloc.add(SearchScreenSearched(keyword: keyword, filter: selected));
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/screen/search/search_screen_bloc.dart';
import 'package:masiro/bloc/screen/search/search_screen_event.dart';
import 'package:masiro/bloc/screen/search/search_screen_state.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';

/// 首页顶部的「假搜索框」：点击后进入全屏的搜索输入页。
///
/// 这里不用 `SearchBar`/`SearchAnchor`，避免它在宽屏下把搜索视图停靠成半屏。
class SearchTopBar extends StatelessWidget {
  const SearchTopBar({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final bloc = context.read<SearchScreenBloc>();
    final colorScheme = context.colorScheme();
    final textTheme = context.textTheme();
    final state = bloc.state;
    final currentFilter = state is SearchScreenLoadedState
        ? state.isOriginal
        : null;
    final isFiltered = currentFilter != null;

    return Padding(
      padding: const EdgeInsets.all(8),
      child: Material(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () async {
            final keyword = await context.push<String>(RoutePath.searchInput);
            if (keyword != null && keyword.isNotEmpty) {
              bloc.add(SearchScreenSearched(keyword: keyword));
            }
          },
          child: SizedBox(
            height: 56,
            child: Row(
              children: [
                const SizedBox(width: 16),
                const Icon(Icons.search),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    localizations.searchHint,
                    style: textTheme.bodyLarge,
                  ),
                ),
                IconButton(
                  icon: Icon(
                    isFiltered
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

  /// 弹筛选面板：全部 / 原作 / 译作。选完后用同一关键词重新搜索。
  Future<void> _pickFilter(BuildContext context, SearchScreenBloc bloc) async {
    final localizations = context.localizations();
    final state = bloc.state;
    final current = state is SearchScreenLoadedState ? state.isOriginal : null;
    final keyword = state is SearchScreenLoadedState ? state.keyword : '';

    final selected = await showDialog<String>(
      context: context,
      builder: (context) {
        return SimpleDialog(
          title: Text(localizations.filterOptions),
          children: [
            for (final option in const ['all', 'original', 'translated'])
              ListTile(
                title: Text(_filterLabel(localizations, option)),
                trailing: _matches(option, current)
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.of(context).pop(option),
              ),
          ],
        );
      },
    );
    if (selected == null) {
      return;
    }
    bloc.add(
      SearchScreenSearched(
        keyword: keyword,
        isOriginal: switch (selected) {
          'original' => true,
          'translated' => false,
          _ => null,
        },
      ),
    );
  }

  bool _matches(String option, bool? current) {
    return switch (option) {
      'original' => current ?? false,
      'translated' => current == false,
      _ => current == null,
    };
  }

  String _filterLabel(AppLocalizations localizations, String option) {
    return switch (option) {
      'original' => localizations.originalBook,
      'translated' => localizations.translatedWork,
      _ => localizations.filterAll,
    };
  }
}

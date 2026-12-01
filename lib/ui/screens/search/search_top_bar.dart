import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/screen/search/search_screen_bloc.dart';
import 'package:masiro/bloc/screen/search/search_screen_event.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';

/// 首页顶部的「假搜索框」：点击后进入全屏输入页 [SearchInputScreen]。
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
                const IconButton(
                  icon: Icon(Icons.filter_list_rounded),
                  onPressed: null,
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

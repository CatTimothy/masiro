import 'package:masiro/data/repository/model/favorites_order.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/l10n/app_localizations.dart';

/// 由本机收藏生成筛选面板的选项：只列出收藏里有的标签，常用的在前。
NovelFilterOptions favoritesFilterOptions(
  AppLocalizations localizations,
  List<Novel> novels,
) {
  final names = <String, String>{};
  final counts = <String, int>{};
  for (final novel in novels) {
    for (final MapEntry(key: id, value: name) in novel.tagsById.entries) {
      names[id] = name;
      counts[id] = (counts[id] ?? 0) + 1;
    }
  }
  final ids = names.keys.toList()
    ..sort((a, b) {
      final order = counts[b]!.compareTo(counts[a]!);
      return order != 0 ? order : names[a]!.compareTo(names[b]!);
    });
  return NovelFilterOptions(
    statuses: [
      FilterOption(
        value: NovelFilter.statusOngoing,
        label: localizations.novelStatusOngoing,
      ),
      FilterOption(
        value: NovelFilter.statusCompleted,
        label: localizations.novelStatusCompleted,
      ),
    ],
    // 收藏有自己的排序方式，取值是 [FavoritesSort] 的名称。
    orders: [
      for (final sort in FavoritesSort.values)
        FilterOption(
          value: sort.name,
          label: switch (sort) {
            FavoritesSort.recentRead => localizations.favoritesSortRecentRead,
            FavoritesSort.updated => localizations.favoritesSortUpdated,
            FavoritesSort.title => localizations.favoritesSortTitle,
            FavoritesSort.collections => localizations.novelOrderCollections,
            FavoritesSort.words => localizations.novelOrderWords,
            FavoritesSort.site => localizations.favoritesSortSite,
          },
        ),
    ],
    hasReadState: true,
    tags: [for (final id in ids) FilterTag(id: id, name: names[id]!)],
  );
}

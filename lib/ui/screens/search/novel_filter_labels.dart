import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/l10n/app_localizations.dart';

/// 正在生效的筛选条件：名称，以及去掉这一项后的条件。
///
/// 搜索与收藏共用；名称还没加载到的取值先不列出。
List<({String label, NovelFilter without})> activeNovelFilters(
  AppLocalizations localizations,
  NovelFilter filter,
  NovelFilterOptions options,
) =>
    [
      if (filter.original case final original?)
        (
          label: original
              ? localizations.originalBook
              : localizations.translatedWork,
          without: filter.copyWith(clearOriginal: true),
        ),
      if (filter.read case final read?)
        (
          label: read
              ? localizations.favoritesFilterRead
              : localizations.favoritesFilterUnread,
          without: filter.copyWith(clearRead: true),
        ),
      for (final option in options.statuses)
        if (option.value == filter.status)
          (label: option.label, without: filter.copyWith(clearStatus: true)),
      for (final option in options.orders)
        if (option.value == filter.order)
          (label: option.label, without: filter.copyWith(clearOrder: true)),
      for (final tag in options.tags)
        if (filter.tags.contains(tag.id))
          (
            label: tag.name,
            without: filter.copyWith(tags: {...filter.tags}..remove(tag.id)),
          ),
    ];

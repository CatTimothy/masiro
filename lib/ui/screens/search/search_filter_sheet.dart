import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

/// 搜索筛选面板：状态 / 排序 / 原创翻译 / 标签。
///
/// 选项默认来自「所有小说」页表单（见 `parseNovelFilterOptions`），不写死取值；
/// 收藏页传入由本机收藏生成的选项，不需要网络。
class SearchFilterSheet extends StatefulWidget {
  const SearchFilterSheet({super.key, required this.initial, this.options});

  final NovelFilter initial;
  final NovelFilterOptions? options;

  /// 弹出面板；返回 null 表示用户取消。
  static Future<NovelFilter?> show(
    BuildContext context,
    NovelFilter initial, {
    NovelFilterOptions? options,
  }) {
    return showModalBottomSheet<NovelFilter>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SearchFilterSheet(initial: initial, options: options),
    );
  }

  @override
  State<SearchFilterSheet> createState() => _SearchFilterSheetState();
}

class _SearchFilterSheetState extends State<SearchFilterSheet> {
  late NovelFilter _filter = widget.initial;
  late Future<NovelFilterOptions> _optionsFuture;

  @override
  void initState() {
    super.initState();
    final options = widget.options;
    _optionsFuture = options == null
        ? getIt<MasiroRepository>().getFilterOptions()
        : SynchronousFuture(options);
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      localizations.filterOptions,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _filter = NovelFilter.none),
                    child: Text(localizations.reset),
                  ),
                ],
              ),
            ),
            Flexible(
              child: FutureBuilder<NovelFilterOptions>(
                future: _optionsFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(child: AppLoadingIndicator()),
                    );
                  }
                  final options = snapshot.data ?? NovelFilterOptions.empty;
                  return ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    children: [
                      _buildOriginalSection(context),
                      if (options.hasReadState)
                        _buildOptionsSection(
                          context,
                          title: localizations.historyReadingRecords,
                          options: [
                            FilterOption(
                              value: 'true',
                              label: localizations.favoritesFilterRead,
                            ),
                            FilterOption(
                              value: 'false',
                              label: localizations.favoritesFilterUnread,
                            ),
                          ],
                          selected: _filter.read?.toString(),
                          onSelected: (value) => setState(() {
                            _filter = value == null
                                ? _filter.copyWith(clearRead: true)
                                : _filter.copyWith(read: value == 'true');
                          }),
                        ),
                      if (options.statuses.isNotEmpty)
                        _buildOptionsSection(
                          context,
                          title: localizations.status,
                          options: options.statuses,
                          selected: _filter.status,
                          onSelected: (value) => setState(() {
                            _filter = value == null
                                ? _filter.copyWith(clearStatus: true)
                                : _filter.copyWith(status: value);
                          }),
                        ),
                      if (options.orders.isNotEmpty)
                        _buildOptionsSection(
                          context,
                          title: localizations.sortBy,
                          options: options.orders,
                          selected: _filter.order,
                          onSelected: (value) => setState(() {
                            _filter = value == null
                                ? _filter.copyWith(clearOrder: true)
                                : _filter.copyWith(order: value);
                          }),
                        ),
                      if (options.tags.isNotEmpty)
                        _buildTagsSection(context, options),
                      const SizedBox(height: 12),
                    ],
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(_filter),
                child: Text(localizations.confirm),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOriginalSection(BuildContext context) {
    final localizations = context.localizations();
    final isUnlimited = _filter.original == null;
    return _Section(
      title: localizations.originalBook,
      child: Wrap(
        spacing: 8,
        children: [
          ChoiceChip(
            label: Text(localizations.filterAll),
            selected: isUnlimited,
            onSelected: (_) => setState(
              () => _filter = _filter.copyWith(clearOriginal: true),
            ),
          ),
          ChoiceChip(
            label: Text(localizations.originalBook),
            selected: _filter.original ?? false,
            onSelected: (_) => setState(
              () => _filter = _filter.copyWith(original: true),
            ),
          ),
          ChoiceChip(
            label: Text(localizations.translatedWork),
            selected: !(_filter.original ?? true),
            onSelected: (_) => setState(
              () => _filter = _filter.copyWith(original: false),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOptionsSection(
    BuildContext context, {
    required String title,
    required List<FilterOption> options,
    required String? selected,
    required void Function(String? value) onSelected,
  }) {
    return _Section(
      title: title,
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final option in options)
            ChoiceChip(
              label: Text(option.label),
              selected: selected == option.value,
              onSelected: (isSelected) =>
                  onSelected(isSelected ? option.value : null),
            ),
        ],
      ),
    );
  }

  Widget _buildTagsSection(BuildContext context, NovelFilterOptions options) {
    final localizations = context.localizations();
    final grouped = options.groupedTags;
    return _Section(
      title: localizations.tagFilter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final entry in grouped.entries) ...[
            if (entry.key.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Text(
                  entry.key,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final tag in entry.value)
                  FilterChip(
                    label: Text(tag.name),
                    selected: _filter.tags.contains(tag.id),
                    onSelected: (isSelected) => setState(() {
                      final tags = Set<String>.of(_filter.tags);
                      if (isSelected) {
                        tags.add(tag.id);
                      } else {
                        tags.remove(tag.id);
                      }
                      _filter = _filter.copyWith(tags: tags);
                    }),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

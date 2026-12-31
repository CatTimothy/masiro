import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/favorites_order.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/misc/responsive.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:masiro/ui/widgets/novel_summary_card.dart';
import 'package:masiro/ui/widgets/selection_overlay.dart';

/// 各显示方式的网格布局；[width] 是窗口宽度。
SliverGridDelegate favoritesGridDelegate(
  FavoritesView view,
  double width,
  TextScaler textScaler,
) {
  return switch (view) {
    FavoritesView.card => SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: listGridColumns(width),
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        mainAxisExtent: 120,
      ),
    FavoritesView.list => SliverGridDelegateWithFixedCrossAxisCount(
        // 清单每本只占一行，宽屏也不分栏。
        crossAxisCount: 1,
        mainAxisExtent: 28 + textScaler.scale(20),
      ),
    FavoritesView.grid => SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: homeGridColumns(width),
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.54,
      ),
  };
}

/// 收藏里的一本小说：按 [view] 显示，多选时叠加勾选状态。
class FavoriteNovelItem extends StatelessWidget {
  const FavoriteNovelItem({
    super.key,
    required this.novel,
    required this.view,
    required this.selecting,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    required this.onRemove,
  });

  final Novel novel;
  final FavoritesView view;

  /// 是否处于多选状态。
  final bool selecting;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final item = switch (view) {
      FavoritesView.card => NovelSummaryCard(
          title: novel.title,
          lvLimit: novel.lvLimit,
          coverImage: novel.coverImg,
          author: novel.author,
          meta: novel.lastUpdated,
          updatedAt: novel.lastUpdatedTime ?? '',
          // 与首页搜索结果保持一致：标题固定一行 + 省略号。
          titleMaxLines: 1,
          isCollected: true,
          onCollectPressed: selecting ? null : onRemove,
          onTap: onTap,
          onLongPress: onLongPress,
        ),
      FavoritesView.list => _buildRow(context),
      FavoritesView.grid => _buildCover(context),
    };
    return SelectableItemOverlay(
      selecting: selecting,
      selected: selected,
      // Card 自带 4 的外边距。
      margin: EdgeInsets.all(view == FavoritesView.card ? 4 : 0),
      radius: switch (view) {
        FavoritesView.card => 12,
        FavoritesView.list => 6,
        FavoritesView.grid => 10,
      },
      badgeAlignment: view == FavoritesView.list
          ? Alignment.centerRight
          : Alignment.topRight,
      child: item,
    );
  }

  Widget _buildRow(BuildContext context) {
    final theme = Theme.of(context);
    final details = [
      // 放不下时从后面省略，所以最新话排在最前。
      novel.lastUpdated,
      novel.lastUpdatedTime,
      novel.author,
    ].whereType<String>().where((text) => text.isNotEmpty).join(' · ');
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: EdgeInsets.fromLTRB(8, 0, selecting ? 36 : 8, 0),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Text(
                ZhConversion.convert(novel.title),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall,
              ),
            ),
            if (details.isNotEmpty) ...[
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: Text(
                  ZhConversion.convert(details),
                  maxLines: 1,
                  softWrap: false,
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCover(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        // 封面、书名与选中描边之间留出距离。
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: novel.coverImg.isEmpty
                    ? ColoredBox(
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: const Icon(Icons.menu_book_rounded),
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) => CachedImage(
                          url: novel.coverImg.toUrl(),
                          fit: BoxFit.cover,
                          decodeWidth: (constraints.maxWidth *
                                  MediaQuery.devicePixelRatioOf(context))
                              .ceil(),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              ZhConversion.convert(novel.title),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

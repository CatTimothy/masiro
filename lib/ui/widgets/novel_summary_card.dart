import 'package:flutter/material.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:masiro/ui/widgets/manual_tooltip.dart';

/// 首页/收藏/搜索结果统一使用的卡片：封面 + 标题 + 作者 + 简介 + 附加信息。
class NovelSummaryCard extends StatelessWidget {
  const NovelSummaryCard({
    super.key,
    required this.title,
    required this.coverImage,
    this.author,
    this.brief,
    this.meta,
    this.updatedAt,
    this.onTap,
    this.onLongPress,
    this.isCollected,
    this.onCollectPressed,
    this.titleMaxLines = 2,
    this.lvLimit = 0,
  });

  final String title;
  final String coverImage;
  final String? author;

  /// 简介，最多显示两行。
  final String? brief;

  /// 附加信息（如最新话）。
  final String? meta;

  /// 更新时间。
  final String? updatedAt;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// 是否已收藏（null 表示未知/加载中，不显示错误图标）。
  final bool? isCollected;
  final VoidCallback? onCollectPressed;

  /// 标题最多几行（横屏传 1，超出显示省略号）。
  final int titleMaxLines;

  /// 访问该作品所需的最低等级（0 表示无限制）。
  /// 大于 0 时在卡片右侧显示感叹号，点击/长按提示需要什么等级。
  final int lvLimit;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme();
    final textTheme = context.textTheme();

    return Card(
      clipBehavior: Clip.hardEdge,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // 封面撑满卡片高度（上下留同样 10 的内边距），宽度按 3:4 比例。
              // 注意：卡片若处在高度不受限的容器里（搜索结果 / 收藏搜索），
              // maxHeight 会是 infinity，直接 clamp 会得到 400 的巨卡，
              // 所以先回退到一个合理高度，再限制上限。
              final availableHeight = constraints.maxHeight.isFinite
                  ? constraints.maxHeight
                  : 120.0;
              final coverHeight = availableHeight.clamp(60.0, 180.0);
              final coverWidth = coverHeight * 3 / 4;
              return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: coverWidth,
                  height: coverHeight,
                  child: coverImage.isEmpty
                      ? ColoredBox(
                          color: colorScheme.surfaceContainerHighest,
                          child: Icon(
                            Icons.menu_book_rounded,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        )
                      : CachedImage(
                          url: coverImage.toUrl(),
                          width: coverWidth,
                          height: coverHeight,
                          fit: BoxFit.cover,
                          decodeWidth: (coverWidth *
                                  MediaQuery.devicePixelRatioOf(context))
                              .ceil(),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ZhConversion.convert(title),
                      maxLines: titleMaxLines,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall,
                    ),
                    if (author != null && author!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        ZhConversion.convert(author!),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall,
                      ),
                    ],
                    if (brief != null && brief!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        ZhConversion.convert(brief!),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall,
                      ),
                    ],
                    if (updatedAt != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        updatedAt!.isEmpty ? '暂无更新' : updatedAt!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall,
                      ),
                    ],
                    if (meta != null && meta!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        ZhConversion.convert(meta!),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (lvLimit > 0)
                // 与搜索结果页的收藏按钮同一位置：卡片右侧。
                ManualTooltip(
                  icon: const Icon(Icons.info_outline_rounded),
                  tooltip: context
                      .localizations()
                      .levelLimitMessage(lvLimit),
                ),
              if (onCollectPressed != null)
                if (isCollected == null)
                  const SizedBox(width: 48, height: 48)
                else
                  IconButton(
                    onPressed: onCollectPressed,
                    icon: Icon(
                      isCollected!
                          ? Icons.bookmark
                          : Icons.bookmark_border_rounded,
                    ),
                  ),
            ],
              );
            },
          ),
        ),
      ),
    );
  }
}

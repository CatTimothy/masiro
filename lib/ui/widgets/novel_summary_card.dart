import 'package:flutter/material.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/html_text.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/ui/widgets/cached_image.dart';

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
    this.isCollected = false,
    this.onCollectPressed,
  });

  final String title;
  final String coverImage;
  final String? author;
  final String? brief;

  /// 附加信息（如最新话）。
  final String? meta;

  /// 更新时间。
  final String? updatedAt;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// 是否已收藏（null 表示未知，不显示图标）。
  final bool isCollected;
  final VoidCallback? onCollectPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme();
    final textTheme = context.textTheme();
    final cleanBrief = brief == null ? '' : stripHtmlText(brief!);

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
              final coverHeight = (constraints.maxHeight - 20).clamp(60.0, 400.0);
              final coverWidth = coverHeight * 3 / 4;
              return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: coverWidth,
                  height: coverHeight,
                  child: CachedImage(
                    url: coverImage.toUrl(),
                    width: coverWidth,
                    height: coverHeight,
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
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall,
                    ),
                    if (author != null && author!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        author!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall,
                      ),
                    ],
                    if (cleanBrief.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        cleanBrief,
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
                        meta!,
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
              if (onCollectPressed != null)
                IconButton(
                  onPressed: onCollectPressed,
                  icon: Icon(
                    isCollected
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

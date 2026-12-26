import 'package:flutter/material.dart';
import 'package:masiro/data/network/forum_parser.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/html_text.dart';
import 'package:masiro/misc/image_cache.dart';
import 'package:masiro/misc/time_ago.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/widgets/cached_image.dart';

String forumPostTypeLabel(BuildContext context, int type) {
  final localizations = context.localizations();
  return switch (type) {
    1 => localizations.forumTypeChat,
    2 => localizations.forumTypeWater,
    3 => localizations.forumTypeTranslation,
    4 => localizations.forumTypeCoin,
    _ => localizations.forumTypeChat,
  };
}

class ForumPostCard extends StatelessWidget {
  const ForumPostCard({
    super.key,
    required this.post,
    required this.onTap,
    required this.onLike,
  });

  final ForumPostItem post;
  final VoidCallback onTap;
  final VoidCallback onLike;

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final theme = Theme.of(context);
    final preview = stripHtmlText(post.contentHtml);
    final time = post.createdAt == null
        ? ''
        : timeAgo(post.createdAt!.toIso8601String());
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (post.authorAvatar.isNotEmpty)
                    ClipOval(
                      child: CachedImage(
                        url: post.authorAvatar.toUrl(),
              cacheKind: ImageCacheKind.avatar,
                        width: 30,
                        height: 30,
                      ),
                    )
                  else
                    Icon(
                      Icons.account_circle_outlined,
                      size: 30,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      ZhConversion.convert(post.authorName),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                  if (time.isNotEmpty)
                    Text(time, style: theme.textTheme.labelSmall),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (post.topPost)
                    Padding(
                      padding: const EdgeInsets.only(right: 6, top: 2),
                      child: _Badge(
                        label: localizations.forumPinned,
                        color: theme.colorScheme.tertiaryContainer,
                        textColor: theme.colorScheme.onTertiaryContainer,
                      ),
                    ),
                  Expanded(
                    child: Text(
                      ZhConversion.convert(post.title),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  _Badge(
                    label: forumPostTypeLabel(context, post.type),
                    color: theme.colorScheme.secondaryContainer,
                    textColor: theme.colorScheme.onSecondaryContainer,
                  ),
                  if (post.refinement)
                    _Badge(
                      label: localizations.forumRefinement,
                      color: theme.colorScheme.primaryContainer,
                      textColor: theme.colorScheme.onPrimaryContainer,
                    ),
                  if (post.cost > 0)
                    _Badge(
                      label: '${post.cost}G',
                      color: theme.colorScheme.errorContainer,
                      textColor: theme.colorScheme.onErrorContainer,
                    ),
                ],
              ),
              if (preview.isNotEmpty) ...[
                const SizedBox(height: 7),
                Text(
                  ZhConversion.convert(preview),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.mode_comment_outlined,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 3),
                  Text('${post.replyCount}'),
                  const SizedBox(width: 12),
                  Icon(
                    Icons.visibility_outlined,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 3),
                  Text('${post.viewCount}'),
                  const Spacer(),
                  InkWell(
                    onTap: onLike,
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            post.liked
                                ? Icons.thumb_up_alt_rounded
                                : Icons.thumb_up_alt_outlined,
                            size: 16,
                            color: post.liked
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '${post.thumbUp}',
                            style: post.liked
                                ? TextStyle(color: theme.colorScheme.primary)
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.label,
    required this.color,
    required this.textColor,
  });

  final String label;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: textColor,
              ),
        ),
      ),
    );
  }
}

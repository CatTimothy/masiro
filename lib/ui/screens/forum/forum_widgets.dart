import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/network/forum_parser.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/html_text.dart';
import 'package:masiro/misc/image_cache.dart';
import 'package:masiro/misc/router.dart';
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

/// 帖子作者的头像 + 名字，点击进入作者的个人主页。
class ForumAuthor extends StatelessWidget {
  const ForumAuthor({
    super.key,
    required this.userId,
    required this.name,
    required this.avatar,
    required this.avatarSize,
    this.style,
  });

  /// 作者 uid；小于等于 0 表示站点没给，此时不可点击。
  final int userId;
  final String name;
  final String avatar;
  final double avatarSize;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final author = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (avatar.isNotEmpty)
          ClipOval(
            child: CachedImage(
              url: avatar.toUrl(),
              cacheKind: ImageCacheKind.avatar,
              width: avatarSize,
              height: avatarSize,
            ),
          )
        else
          Icon(
            Icons.account_circle_outlined,
            size: avatarSize,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            ZhConversion.convert(name),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );
    // 只占头像和名字的宽度，右侧空白仍属于帖子卡片。
    return Align(
      alignment: AlignmentDirectional.centerStart,
      heightFactor: 1,
      child: userId <= 0
          ? author
          : InkWell(
              onTap: () =>
                  context.push('${RoutePath.userCenter}?user_id=$userId'),
              borderRadius: BorderRadius.circular(avatarSize / 2),
              child: author,
            ),
    );
  }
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
                  Expanded(
                    child: ForumAuthor(
                      userId: post.userId,
                      name: post.authorName,
                      avatar: post.authorAvatar,
                      avatarSize: 30,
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

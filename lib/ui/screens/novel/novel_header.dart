import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/ui/widgets/cached_image.dart';

class NovelHeader extends StatelessWidget {
  final NovelDetailHeader header;

  /// 上次读到的章节名，为空时不显示。
  final String? lastReadChapterTitle;

  const NovelHeader({super.key, required this.header, this.lastReadChapterTitle});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final textTheme = context.textTheme();
    const coverWidth = 160.0;

    return Row(
      children: [
        GestureDetector(
          onTap: () => context.push(
            RoutePath.imageViewer,
            extra: {'url': header.coverImg.toUrl()},
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: CachedImage(
              url: header.coverImg.toUrl(),
              width: coverWidth,
              height: coverWidth / coverRatio,
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: SelectionArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    header.title,
                    style: textTheme.titleLarge,
                  ),
                ),
                Text(
                  '${localizations.author}: ${header.author}',
                  style: textTheme.bodyLarge,
                ),
                Text(
                  '${localizations.translator}: ${header.translators.join(', ')}',
                  style: textTheme.bodyLarge,
                ),
                Text(
                  '${localizations.status}: ${header.status}',
                  style: textTheme.bodyLarge,
                ),
                if (header.tags.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final tag in header.tags)
                          Chip(
                            label: Text(tag),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            labelStyle: textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                if (header.updateTitle != null)
                  Text(
                    '更新: ${header.updateTitle}'
                    '${header.updateTime == null ? '' : ' ${header.updateTime}'}',
                    style: textTheme.bodyLarge,
                  ),
                if (header.comments != null ||
                    header.likes != null ||
                    header.collections != null ||
                    header.views != null)
                  Text(
                    '热度: '
                    '${header.comments ?? '-'}评论 '
                    '${header.likes ?? '-'}点赞 '
                    '${header.collections ?? '-'}收藏 '
                    '${header.views ?? '-'}阅读',
                    style: textTheme.bodyLarge,
                  ),
                if (header.words != null || header.chapterCount != null)
                  Text(
                    '字数: ${header.words ?? '-'}字'
                    '共 ${header.chapterCount ?? '-'}话',
                    style: textTheme.bodyLarge,
                  ),
                if ((header.originalInfo ?? '').isNotEmpty)
                  Text(
                    header.originalInfo!,
                    style: textTheme.bodyLarge,
                  ),
                if (lastReadChapterTitle != null)
                  Text(
                    '${localizations.continueReading}: $lastReadChapterTitle',
                    style: textTheme.bodyLarge,
                  ),
                if (isDesktop)
                  Text(
                    '${localizations.originalBook}: ${header.originalBook}',
                    style: textTheme.bodyLarge,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

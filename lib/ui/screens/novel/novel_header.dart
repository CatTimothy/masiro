import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/masiro_content_link.dart';
import 'package:masiro/misc/masiro_link_target.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:masiro/ui/widgets/keyboard_control.dart';
import 'package:masiro/ui/widgets/linkified_text.dart';

class NovelHeader extends StatefulWidget {
  final NovelDetailHeader header;

  /// 上次读到的章节名，为空时不显示。
  final String? lastReadChapterTitle;

  /// Whether the header is drawn over the dark cover background.
  final bool onCoverBackground;

  const NovelHeader({
    super.key,
    required this.header,
    this.lastReadChapterTitle,
    this.onCoverBackground = false,
  });

  @override
  State<NovelHeader> createState() => _NovelHeaderState();
}

class _NovelHeaderState extends State<NovelHeader> {
  final GlobalKey _infoKey = GlobalKey();

  /// 右侧信息块的实际高度：宽屏时让封面按比例长到同样高。
  double? _infoHeight;

  void _measureInfo() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final box = _infoKey.currentContext?.findRenderObject() as RenderBox?;
      final height = box?.size.height;
      if (height == null || height <= 0) {
        return;
      }
      if (_infoHeight == null || (_infoHeight! - height).abs() > 1) {
        setState(() => _infoHeight = height);
      }
    });
  }

  /// 作者链接有对应的原生页（如个人主页）就打开；站点给的是作品列表链接、
  /// 或没有链接时，用作者名搜索。
  void _openAuthor(NovelDetailHeader header) {
    final url = header.authorUrl;
    if (url.isNotEmpty) {
      final absolute = absoluteMasiroUrl(url);
      final location = masiroLinkTargetFromUrl(absolute)?.location;
      final isListing = location == RoutePath.home ||
          (location == null && isMasiroInternalUrl(absolute));
      if (!isListing) {
        openMasiroContentLink(context, url);
        return;
      }
    }
    context.push(RoutePath.search, extra: {'keyword': header.author});
  }

  @override
  Widget build(BuildContext context) {
    final header = widget.header;
    String zh(String value) => ZhConversion.convert(value);
    final lastReadChapterTitle = widget.lastReadChapterTitle;
    final localizations = context.localizations();
    final baseTextTheme = context.textTheme();
    final textTheme = widget.onCoverBackground
        ? baseTextTheme.apply(
            bodyColor: Colors.white,
            displayColor: Colors.white,
          )
        : baseTextTheme;
    const coverWidth = 160.0;
    final cover = KeyboardControl(
      onActivate: () => context.push(
        RoutePath.imageViewer,
        extra: {'url': header.coverImg.toUrl()},
      ),
      child: GestureDetector(
        onTap: () => context.push(
          RoutePath.imageViewer,
          extra: {'url': header.coverImg.toUrl()},
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: CachedImage(
            url: header.coverImg.toUrl(),
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
    // 站点只给原创作品标类型，翻译作品从译者判断。
    final type = switch (header.type) {
      '原创' || '原創' => localizations.novelTypeOriginal,
      '' when header.translators.isNotEmpty => localizations.novelTypeTranslated,
      final other => zh(other),
    };
    Widget buildInfo({required bool centered}) {
      final meta = Column(
        crossAxisAlignment:
            centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              zh(header.title),
              style: textTheme.titleLarge,
              textAlign: centered ? TextAlign.center : TextAlign.start,
            ),
          ),
          Wrap(
            alignment: centered ? WrapAlignment.center : WrapAlignment.start,
            children: [
              Text('${localizations.author}: ', style: textTheme.bodyLarge),
              if (header.author.isEmpty)
                Text('-', style: textTheme.bodyLarge)
              else
                InkWell(
                  onTap: () => _openAuthor(header),
                  child: Text(
                    zh(header.author),
                    style: textTheme.bodyLarge?.copyWith(
                      color: widget.onCoverBackground
                          ? null
                          : context.colorScheme().primary,
                      decoration: TextDecoration.underline,
                      decorationColor: widget.onCoverBackground
                          ? Colors.white
                          : context.colorScheme().primary,
                    ),
                  ),
                ),
            ],
          ),
          if (type.isNotEmpty)
            Text(
              '${localizations.novelType}: $type',
              style: textTheme.bodyLarge,
              textAlign: centered ? TextAlign.center : TextAlign.start,
            ),
          if (header.translators.isNotEmpty)
            Text(
              '${localizations.translator}: '
              '${zh(header.translators.join(', '))}',
              style: textTheme.bodyLarge,
              textAlign: centered ? TextAlign.center : TextAlign.start,
            ),
          Text(
            '${localizations.status}: ${zh(header.status)}',
            style: textTheme.bodyLarge,
            textAlign: centered ? TextAlign.center : TextAlign.start,
          ),
          if (header.tags.isNotEmpty)
            Padding(
              // 上下留白一致，避免标签块上下间距不一样
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Wrap(
                alignment:
                    centered ? WrapAlignment.center : WrapAlignment.start,
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final tag in header.tags)
                    ActionChip(
                      label: Text(zh(tag)),
                      onPressed: () => context.push(
                        RoutePath.search,
                        extra: {'tagName': tag},
                      ),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      labelStyle: baseTextTheme.bodySmall,
                    ),
                ],
              ),
            ),
        ],
      );
      final details = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (header.updateTitle != null)
            Text(
              '${localizations.novelUpdated}: ${zh(header.updateTitle!)}'
              '${header.updateTime == null ? '' : ' ${header.updateTime}'}',
              style: textTheme.bodyLarge,
            ),
          if (header.comments != null ||
              header.likes != null ||
              header.collections != null ||
              header.views != null)
            Text(
              '${localizations.novelPopularity}: '
              '${localizations.novelPopularityValue(
                '${header.comments ?? '-'}',
                '${header.likes ?? '-'}',
                '${header.collections ?? '-'}',
                '${header.views ?? '-'}',
              )}',
              style: textTheme.bodyLarge,
            ),
          if (header.words != null || header.chapterCount != null)
            Text(
              '${localizations.novelLength}: '
              '${localizations.novelLengthValue(
                '${header.words ?? '-'}',
                '${header.chapterCount ?? '-'}',
              )}',
              style: textTheme.bodyLarge,
            ),
          if ((header.originalInfo ?? '').isNotEmpty)
            LinkifiedText(
              zh(header.originalInfo!),
              style: textTheme.bodyLarge,
              linkColor: widget.onCoverBackground ? Colors.white : null,
            ),
          if (lastReadChapterTitle != null)
            Text(
              '${localizations.continueReading}: $lastReadChapterTitle',
              style: textTheme.bodyLarge,
            ),
        ],
      );
      return SelectionArea(
        key: _infoKey,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (centered)
              SizedBox(width: double.infinity, child: meta)
            else
              meta,
            // 只有封面下方的标题/作者/翻译/状态/tag 居中，下面的信息保持左对齐。
            details,
          ],
        ),
      );
    }

    // 窄屏（手机竖屏）时右侧信息会超过封面高度，观感很差：
    // 直接把信息放到封面下方，宽度和下面的简介一致。
    return LayoutBuilder(
      builder: (context, constraints) {
        final stack = constraints.maxWidth < 560;
        if (stack) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: SizedBox(
                  width: coverWidth,
                  height: coverWidth / coverRatio,
                  child: cover,
                ),
              ),
              const SizedBox(height: 16),
              buildInfo(centered: true),
            ],
          );
        }
        // 宽屏保持「封面在左、信息在右」，封面按原始比例长到和右侧信息一样高。
        final infoHeight = _infoHeight ?? coverWidth / coverRatio;
        var coverHeight = infoHeight;
        var coverW = coverHeight * coverRatio;
        final maxCoverWidth = constraints.maxWidth * 0.45;
        if (coverW > maxCoverWidth) {
          coverW = maxCoverWidth;
          coverHeight = coverW / coverRatio;
        }
        _measureInfo();
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: coverW,
              height: coverHeight,
              child: cover,
            ),
            const SizedBox(width: 20),
            Expanded(child: buildInfo(centered: false)),
          ],
        );
      },
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/approximate_count.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/masiro_content_link.dart';
import 'package:masiro/misc/masiro_link_target.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:masiro/ui/widgets/keyboard_control.dart';
import 'package:masiro/ui/widgets/linkified_text.dart';

class NovelHeader extends StatefulWidget {
  final int novelId;
  final NovelDetailHeader header;

  /// 上次读到的章节名，为空时不显示。
  final String? lastReadChapterTitle;

  /// Whether the header is drawn over the dark cover background.
  final bool onCoverBackground;

  const NovelHeader({
    super.key,
    required this.novelId,
    required this.header,
    this.lastReadChapterTitle,
    this.onCoverBackground = false,
  });

  @override
  State<NovelHeader> createState() => _NovelHeaderState();
}

class _NovelHeaderState extends State<NovelHeader> {
  final GlobalKey _infoKey = GlobalKey();

  /// 显示详细数字；默认只显示大概（如「281万」）。
  bool _exactNumbers = false;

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

  /// 作者、译者的链接有对应的原生页（如个人主页）就打开；站点给的是作品
  /// 列表链接、或没有链接时，用名字搜索。
  void _openPerson(String name, String url) {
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
    context.push(RoutePath.search, extra: {'keyword': name});
  }

  bool _findingUser = false;

  /// 长按作者、译者：进用户主页。站点多半只给名字，要先按名字找到用户。
  Future<void> _openUserPage(String name, String url) async {
    if (_findingUser) {
      return;
    }
    final location = url.isEmpty
        ? null
        : masiroLinkTargetFromUrl(absoluteMasiroUrl(url))?.location;
    if (location != null && location.startsWith('${RoutePath.userCenter}?')) {
      unawaited(context.push(location));
      return;
    }
    _findingUser = true;
    final int? userId;
    try {
      userId = await getIt<MasiroRepository>()
          .findUserIdByName(name, novelId: widget.novelId);
    } catch (error) {
      // 资历没查到就不能确定是本人，不打开。
      if (mounted) {
        toFailure(error).localizedMessage(context.localizations()).toast();
      }
      return;
    } finally {
      _findingUser = false;
    }
    if (!mounted) {
      return;
    }
    if (userId == null) {
      context
          .localizations()
          .userPageNotFound(ZhConversion.convert(name))
          .toast();
      return;
    }
    unawaited(context.push('${RoutePath.userCenter}?user_id=$userId'));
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
    final muted = widget.onCoverBackground
        ? Colors.white70
        : context.colorScheme().onSurfaceVariant;
    Widget buildInfo({required bool centered}) {
      final textAlign = centered ? TextAlign.center : TextAlign.start;
      final wrapAlign = centered ? WrapAlignment.center : WrapAlignment.start;
      final badges = [
        if (type.isNotEmpty) type,
        if (header.status.isNotEmpty) zh(header.status),
      ];
      final stats = [
        (localizations.novelStatComments, header.comments),
        (localizations.novelStatLikes, header.likes),
        (localizations.novelStatCollections, header.collections),
        (localizations.novelStatViews, header.views),
      ].where((stat) => stat.$2 != null).toList();
      // 点一下看作品，长按进用户主页。
      Widget personLink(String name, String url) {
        final color = widget.onCoverBackground
            ? Colors.white
            : context.colorScheme().primary;
        return InkWell(
          onTap: () => _openPerson(name, url),
          onLongPress: () => unawaited(_openUserPage(name, url)),
          child: Text(
            zh(name),
            textAlign: textAlign,
            style: textTheme.bodyMedium?.copyWith(
              color: color,
              decoration: TextDecoration.underline,
              decorationColor: color,
            ),
          ),
        );
      }

      final meta = Column(
        crossAxisAlignment:
            centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text(
            zh(header.title),
            style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
            textAlign: textAlign,
          ),
          if (badges.isNotEmpty)
            Wrap(
              alignment: wrapAlign,
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final badge in badges)
                  _Badge(badge, onCoverBackground: widget.onCoverBackground),
              ],
            ),
          Wrap(
            alignment: wrapAlign,
            children: [
              Text(
                '${localizations.author}  ',
                style: textTheme.bodyMedium?.copyWith(color: muted),
              ),
              if (header.author.isEmpty)
                Text('-', style: textTheme.bodyMedium)
              else
                personLink(header.author, header.authorUrl),
            ],
          ),
          if (header.translators.isNotEmpty)
            Wrap(
              alignment: wrapAlign,
              children: [
                Text(
                  '${localizations.translator}  ',
                  style: textTheme.bodyMedium?.copyWith(color: muted),
                ),
                for (final (index, name) in header.translators.indexed) ...[
                  if (index > 0) Text('、', style: textTheme.bodyMedium),
                  personLink(
                    name,
                    header.translatorUrls.elementAtOrNull(index) ?? '',
                  ),
                ],
              ],
            ),
          if (header.tags.isNotEmpty)
            Wrap(
              alignment: wrapAlign,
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
                    labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                    labelStyle: baseTextTheme.bodySmall,
                  ),
              ],
            ),
        ],
      );

      final source = header.originalBook.isNotEmpty
          ? header.originalBook
          : header.originalInfo ?? '';
      final locale = Localizations.localeOf(context);
      String format(int? value) => value == null
          ? '-'
          : _exactNumbers
              ? NumberFormat.decimalPattern().format(value)
              : approximateCount(value, locale);
      // 点一下在大概数字和详细数字之间切换。
      Widget toggle({required Widget child}) => InkWell(
            onTap: () => setState(() => _exactNumbers = !_exactNumbers),
            child: child,
          );
      Widget value(String text) => Text(text, style: textTheme.bodyMedium);
      final rows = <(String, Widget)>[
        if ((header.updateTitle ?? '').isNotEmpty)
          (
            localizations.novelUpdated,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                value(zh(header.updateTitle!)),
                if ((header.updateTime ?? '').isNotEmpty)
                  Text(
                    _withoutSeconds(header.updateTime!),
                    style: textTheme.bodySmall?.copyWith(color: muted),
                  ),
              ],
            ),
          ),
        if (header.words != null || header.chapterCount != null)
          (
            localizations.novelLength,
            toggle(
              child: value(
                localizations.novelLengthValue(
                  format(header.words),
                  format(header.chapterCount),
                ),
              ),
            ),
          ),
        if (source.isNotEmpty)
          (
            localizations.novelSource,
            LinkifiedText(
              zh(source),
              style: textTheme.bodyMedium,
              linkColor: widget.onCoverBackground ? Colors.white : null,
            ),
          ),
        if (lastReadChapterTitle != null)
          (localizations.continueReading, value(lastReadChapterTitle)),
      ];

      return SelectionArea(
        key: _infoKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 14,
          children: [
            // 书名到标签在封面下方时居中，数据和说明保持左对齐。
            SizedBox(width: double.infinity, child: meta),
            if (stats.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: toggle(
                  child: Row(
                  children: [
                    for (final (label, count) in stats)
                      Expanded(
                        child: Column(
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                format(count),
                                style: textTheme.titleMedium,
                              ),
                            ),
                            Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  textTheme.bodySmall?.copyWith(color: muted),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                ),
              ),
            if (rows.isNotEmpty)
              Table(
                columnWidths: const {
                  0: IntrinsicColumnWidth(),
                  1: FlexColumnWidth(),
                },
                children: [
                  for (final (label, content) in rows)
                    TableRow(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 16, bottom: 6),
                          child: Text(
                            label,
                            style:
                                textTheme.bodyMedium?.copyWith(color: muted),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: content,
                        ),
                      ],
                    ),
                ],
              ),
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

/// 「2026-11-09 12:17:56」→「2026-11-09 12:17」；其它格式原样返回。
String _withoutSeconds(String time) =>
    time.replaceFirstMapped(RegExp(r'(\d{1,2}:\d{2}):\d{2}$'), (m) => m[1]!);

/// 类型、状态的小标签。
class _Badge extends StatelessWidget {
  const _Badge(this.text, {required this.onCoverBackground});

  final String text;
  final bool onCoverBackground;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: onCoverBackground ? Colors.white24 : scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          text,
          style: context.textTheme().labelMedium?.copyWith(
                color: onCoverBackground
                    ? Colors.white
                    : scheme.onSecondaryContainer,
              ),
        ),
      ),
    );
  }
}

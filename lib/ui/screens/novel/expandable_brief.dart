import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/widgets/after_layout.dart';
import 'package:url_launcher/url_launcher.dart';

const _maskHeight = 40.0;
const _defaultMaxHeight = 200.0;

/// 简介里的链接：http(s):// 开头，遇到空白/中文标点结束。
final _linkPattern = RegExp(r'https?://[^\s，。；、）】」』]+');

class ExpandableBrief extends StatefulWidget {
  final String brief;

  const ExpandableBrief({super.key, required this.brief});

  @override
  State<ExpandableBrief> createState() => _ExpandableBriefState();
}

class _ExpandableBriefState extends State<ExpandableBrief> {
  bool isExpanded = false;
  bool isExpandable = false;
  late double intrinsicHeight;

  /// 简介里的链接点击识别器（需要在 dispose 里释放）。
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    super.dispose();
  }

  /// 把简介拆成「普通文字 + 可点击链接」的 span。
  TextSpan _buildBriefSpan(BuildContext context) {
    final textTheme = context.textTheme();
    final baseStyle = textTheme.bodyLarge;
    final linkStyle = baseStyle?.copyWith(
      color: Theme.of(context).colorScheme.primary,
      decoration: TextDecoration.underline,
      decorationColor: Theme.of(context).colorScheme.primary,
    );
    final text = ZhConversion.convert(widget.brief);
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in _linkPattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(text: text.substring(cursor, match.start), style: baseStyle),
        );
      }
      final url = match.group(0)!;
      final recognizer = TapGestureRecognizer()
        ..onTap = () => _openLink(context, url);
      _recognizers.add(recognizer);
      spans.add(TextSpan(text: url, style: linkStyle, recognizer: recognizer));
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor), style: baseStyle));
    }
    return TextSpan(style: baseStyle, children: spans);
  }

  /// 默认用系统浏览器打开；设置里可以改成应用内 WebView。
  Future<void> _openLink(BuildContext context, String url) async {
    if (PreferencesRepository().briefLinkInApp) {
      if (!context.mounted) {
        return;
      }
      await context.push(
        RoutePath.webView,
        extra: {'url': url, 'title': url},
      );
      return;
    }
    try {
      final opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && context.mounted) {
        await context.push(
          RoutePath.webView,
          extra: {'url': url, 'title': url},
        );
      }
    } catch (_) {
      if (!context.mounted) {
        return;
      }
      await context.push(
        RoutePath.webView,
        extra: {'url': url, 'title': url},
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme();
    final localizations = context.localizations();
    final surfaceColor = context.colorScheme().surface;

    final boxDecoration = BoxDecoration(
      gradient: LinearGradient(
        colors: [
          surfaceColor.withValues(alpha: 0.5),
          surfaceColor.withValues(alpha: 1.0),
        ],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ),
    );

    return Stack(
      children: [
        AnimatedContainer(
          constraints: BoxConstraints(
            maxHeight: isExpanded
                ? intrinsicHeight + _maskHeight
                : _defaultMaxHeight + _maskHeight,
          ),
          height: isExpanded ? intrinsicHeight + _maskHeight : null,
          duration: const Duration(milliseconds: 300),
          curve: Curves.fastOutSlowIn,
          clipBehavior: Clip.hardEdge,
          decoration: const BoxDecoration(),
          child: AfterLayout(
            callback: (value) {
              final maxHeight = value.getMaxIntrinsicHeight(value.size.width);
              setState(() {
                intrinsicHeight = maxHeight;
                isExpandable = maxHeight > _defaultMaxHeight;
              });
            },
            child: SelectionArea(
              child: Text.rich(
                _buildBriefSpan(context),
                softWrap: true,
                style: textTheme.bodyLarge,
              ),
            ),
          ),
        ),
        if (isExpandable)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              height: _maskHeight,
              decoration: boxDecoration,
              alignment: Alignment.center,
              child: TextButton(
                onPressed: () => setState(() => isExpanded = !isExpanded),
                child: Text(
                  isExpanded ? localizations.collapse : localizations.expand,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

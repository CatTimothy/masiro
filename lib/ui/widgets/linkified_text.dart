import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/router.dart';
import 'package:url_launcher/url_launcher.dart';

/// 把文本里的 http(s) 链接渲染成可点击的蓝字下划线。
///
/// 默认用系统浏览器打开；设置里「简介链接用应用内打开」打开时用应用内 WebView。
class LinkifiedText extends StatefulWidget {
  const LinkifiedText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow = TextOverflow.clip,
    this.textAlign,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow overflow;
  final TextAlign? textAlign;

  @override
  State<LinkifiedText> createState() => _LinkifiedTextState();
}

class _LinkifiedTextState extends State<LinkifiedText> {
  /// 链接：http(s):// 开头，遇到空白/中文标点结束。
  static final _linkPattern = RegExp(r'https?://[^\s，。；、）】」』]+');

  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    super.dispose();
  }

  TextSpan _buildSpan(BuildContext context) {
    final baseStyle = widget.style;
    final linkStyle = baseStyle?.copyWith(
      color: Theme.of(context).colorScheme.primary,
      decoration: TextDecoration.underline,
      decorationColor: Theme.of(context).colorScheme.primary,
    );
    final text = widget.text;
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
    return Text.rich(
      _buildSpan(context),
      maxLines: widget.maxLines,
      overflow: widget.overflow,
      textAlign: widget.textAlign,
    );
  }
}

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:masiro/misc/masiro_content_link.dart';
import 'package:masiro/misc/web_link.dart';

/// 把简介等文本里的 http(s) 链接渲染成可点击的蓝字下划线。
///
/// 站内链接（作品、论坛等）进原生页面；外部链接默认用系统浏览器打开，
/// 设置里「链接用应用内打开」打开时用应用内 WebView。
class LinkifiedText extends StatefulWidget {
  const LinkifiedText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow = TextOverflow.clip,
    this.textAlign,
    this.linkColor,
  });

  final String text;
  final TextStyle? style;

  /// Optional link color for use on a dark image background.
  final Color? linkColor;
  final int? maxLines;
  final TextOverflow overflow;
  final TextAlign? textAlign;

  @override
  State<LinkifiedText> createState() => _LinkifiedTextState();
}

class _LinkifiedTextState extends State<LinkifiedText> {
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
    final color = widget.linkColor ?? Theme.of(context).colorScheme.primary;
    final linkStyle = baseStyle?.copyWith(
      color: color,
      decoration: TextDecoration.underline,
      decorationColor: color,
    );
    final text = widget.text;
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in webLinkPattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(text: text.substring(cursor, match.start), style: baseStyle),
        );
      }
      final url = match.group(0)!;
      final recognizer = TapGestureRecognizer()
        ..onTap = () => openMasiroContentLink(context, url);
      _recognizers.add(recognizer);
      spans.add(TextSpan(text: url, style: linkStyle, recognizer: recognizer));
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor), style: baseStyle));
    }
    return TextSpan(style: baseStyle, children: spans);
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

/// 把 HTML 文本节点里的裸 URL 补成可点击的 `<a>`。
///
/// 只处理文本节点，不碰标签/属性；已有的 `<a>` 内部也不会重复包裹。
/// 同时识别真白萌几个站点的裸域名短链（如 `masiro.ro/n83`）。
String linkifyHtmlUrls(String html) {
  if (html.isEmpty) {
    return html;
  }
  final output = StringBuffer();
  var anchorDepth = 0;
  var cursor = 0;
  for (final tag in _tagPattern.allMatches(html)) {
    final text = html.substring(cursor, tag.start);
    output.write(anchorDepth == 0 ? _linkifyText(text) : text);
    final rawTag = tag.group(0)!;
    output.write(rawTag);
    if (_anchorOpen.hasMatch(rawTag)) {
      anchorDepth++;
    } else if (_anchorClose.hasMatch(rawTag) && anchorDepth > 0) {
      anchorDepth--;
    }
    cursor = tag.end;
  }
  final tail = html.substring(cursor);
  output.write(anchorDepth == 0 ? _linkifyText(tail) : tail);
  return output.toString();
}

String _linkifyText(String text) {
  if (text.isEmpty) {
    return text;
  }
  final output = StringBuffer();
  var cursor = 0;
  for (final match in _urlPattern.allMatches(text)) {
    final raw = match.group(0)!;
    var url = raw;
    var suffix = '';
    while (url.isNotEmpty && '.,;:!?'.contains(url[url.length - 1])) {
      suffix = '${url[url.length - 1]}$suffix';
      url = url.substring(0, url.length - 1);
    }
    if (url.isEmpty) {
      output.write(raw);
      continue;
    }
    output.write(text.substring(cursor, match.start));
    final href = _hasScheme.hasMatch(url) ? url : 'https://$url';
    output.write('<a href="$href">$url</a>$suffix');
    cursor = match.end;
  }
  if (cursor < text.length) {
    output.write(text.substring(cursor));
  }
  return output.toString();
}

final RegExp _tagPattern = RegExp(r'<[^>]*>', dotAll: true);
final RegExp _anchorOpen = RegExp(r'^<\s*a(?:\s|>)', caseSensitive: false);
final RegExp _anchorClose = RegExp(r'^<\s*/\s*a\s*>', caseSensitive: false);
final RegExp _hasScheme = RegExp(r'^https?://', caseSensitive: false);
final RegExp _urlPattern = RegExp(
  r'''https?://[^\s<>"\'，。；、）】」』：？！“”‘’]+|'''
  r'''(?:masiro\.me|masi\.ro|masiro\.ro)/[^\s<>"\'，。；、）】」』：？！“”‘’]+''',
  caseSensitive: false,
);

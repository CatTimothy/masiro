import 'package:html/parser.dart' as html_parser;

/// 把站点 JSON 里带 HTML 实体的文本还原成普通文本。
///
/// 章节标题里会出现 `&#039;`（单引号）、`&amp;` 这类实体，
/// 网页端由浏览器解码，App 里必须自己解码，否则会直接显示 `&#039;`。
String decodeHtmlEntities(String text) {
  if (!text.contains('&')) {
    return text;
  }
  try {
    return html_parser.parseFragment(text).text ?? text;
  } catch (_) {
    return text;
  }
}

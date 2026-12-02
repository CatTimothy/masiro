/// 调试辅助：把 HTML 里某个关键字附近的片段截出来，便于人工核对结构。
String htmlWindow(
  String html,
  String needle, {
  int before = 400,
  int after = 900,
}) {
  final index = html.indexOf(needle);
  if (index < 0) {
    return '「$needle」未出现（html=${html.length} bytes）';
  }
  final start = (index - before).clamp(0, html.length);
  final end = (index + after).clamp(0, html.length);
  return html.substring(start, end);
}

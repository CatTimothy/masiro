/// 临时调试用：把站点筛选表单里的字段名/选项压缩成若干行日志。
///
/// 用于确定「状态 / 标签 / 排序」这些筛选项对应的真实请求参数名。
/// 定位完成后这个文件与入口都会删除。
List<String> summarizeFilterForm(String html) {
  final lines = <String>[];
  final seen = <String>{};

  void add(String line) {
    if (lines.length >= 400 || !seen.add(line)) {
      return;
    }
    lines.add(line);
  }

  // select 的 name 与它的 option 选项
  for (final select in RegExp(
    r'<select[^>]*name="([^"]+)"[^>]*>([\s\S]*?)</select>',
  ).allMatches(html)) {
    final name = select.group(1)!;
    final options = RegExp(r'<option[^>]*value="([^"]*)"[^>]*>([^<]*)<')
        .allMatches(select.group(2)!)
        .map((m) => '${m.group(1)}=${m.group(2)!.trim()}')
        .join(' | ');
    add('SELECT $name -> $options');
  }

  // 复选框 / 隐藏域：input 的 name + value
  for (final input in RegExp(
    r'<input[^>]*name="([^"]+)"[^>]*>',
  ).allMatches(html)) {
    final tag = input.group(0)!;
    final name = input.group(1)!;
    final value = RegExp(r'value="([^"]*)"').firstMatch(tag)?.group(1) ?? '';
    final type = RegExp(r'type="([^"]*)"').firstMatch(tag)?.group(1) ?? 'text';
    if (name == '_token' || name == '_method') {
      continue;
    }
    add('INPUT[$type] $name = $value');
  }

  // 标签类筛选项常以 data-* 或链接形式出现
  for (final tag in RegExp(
    r'<(?:a|button|label)[^>]*data-([a-z-]+)="([^"]*)"[^>]*>([^<]{0,20})',
  ).allMatches(html)) {
    add('DATA ${tag.group(1)}="${tag.group(2)}" text=${tag.group(3)!.trim()}');
  }

  // 任意元素上的 name=
  for (final m in RegExp(r'name="([^"]+)"').allMatches(html)) {
    add('NAME ${m.group(1)}');
  }

  // 带查询串的链接：标签/排序常以 <a href="...?tag=xx"> 出现
  for (final m in RegExp(r'href="([^"]*\?[^"]*)"').allMatches(html)) {
    final href = m.group(1)!;
    if (href.startsWith('#')) {
      continue;
    }
    add('HREF $href');
  }

  return lines;
}

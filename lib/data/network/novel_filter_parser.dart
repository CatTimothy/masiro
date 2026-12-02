import 'package:masiro/data/repository/model/novel_filter.dart';

/// 从「所有小说」页 HTML 里解析筛选表单。
///
/// 站点是 JS 渲染的，但筛选用的 `<input>`（带 class 与 value）本来就在 HTML 里。
/// 标签的写法在不同区块不完全一致（文字可能在 input 之后、包在 `<label>` 里，
/// 也可能在 input 之前），所以这里前后都找一遍。
NovelFilterOptions parseNovelFilterOptions(String html) {
  final statuses = <FilterOption>[];
  final orders = <FilterOption>[];
  final tags = <FilterTag>[];

  final inputPattern = RegExp(r'<input([^>]*)>', caseSensitive: false);

  for (final match in inputPattern.allMatches(html)) {
    final raw = match.group(1) ?? '';
    final classes = _attr(raw, 'class').split(RegExp(r'\s+'));
    final value = _attr(raw, 'value');
    if (value.isEmpty) {
      continue;
    }
    final label = _labelAround(html, match.start, match.end);
    if (label.isEmpty) {
      continue;
    }

    if (classes.contains('ck-t')) {
      tags.add(
        FilterTag(id: value, name: label, group: _groupBefore(html, match.start)),
      );
    } else if (classes.contains('tag-status')) {
      statuses.add(FilterOption(value: value, label: label));
    } else if (classes.any((c) => c.contains('order')) ||
        _attr(raw, 'name').contains('order') ||
        _attr(raw, 'id').contains('order')) {
      orders.add(FilterOption(value: value, label: label));
    }
  }

  // 排序选项在站点上是 <div class="nv-order" value="1">按收藏数排序</div> 这类
  final orderElement = RegExp(
    r'<(div|li|a|span|button)[^>]*class="([^"]*order[^"]*)"[^>]*>([^<]{1,20})<',
    caseSensitive: false,
  );
  final orderElementValueFirst = RegExp(
    r'<(div|li|a|span|button)[^>]*value="([^"]*)"[^>]*class="([^"]*order[^"]*)"[^>]*>([^<]{1,20})<',
    caseSensitive: false,
  );
  for (final m in orderElement.allMatches(html)) {
    final raw = m.group(0)!;
    final value = _attr(raw, 'value');
    final label = _cleanLabel(m.group(3)!);
    if (value.isNotEmpty && label.isNotEmpty) {
      orders.add(FilterOption(value: value, label: label));
    }
  }
  for (final m in orderElementValueFirst.allMatches(html)) {
    final value = m.group(2)!;
    final label = _cleanLabel(m.group(4)!);
    if (value.isNotEmpty && label.isNotEmpty) {
      orders.add(FilterOption(value: value, label: label));
    }
  }

  return NovelFilterOptions(
    statuses: _dedupe(statuses),
    orders: _dedupe(orders),
    tags: _dedupeTags(tags),
  );
}

String _attr(String raw, String name) {
  final quoted = RegExp('$name\\s*=\\s*"([^"]*)"', caseSensitive: false)
      .firstMatch(raw);
  if (quoted != null) {
    return quoted.group(1)!;
  }
  final single = RegExp("$name\\s*=\\s*'([^']*)'", caseSensitive: false)
      .firstMatch(raw);
  return single?.group(1) ?? '';
}

/// 先取 input 之后的文字（到最近的 `<` 为止，跳过一层标签），取不到再往前找。
String _labelAround(String html, int start, int end) {
  final after = html.substring(end, (end + 160).clamp(0, html.length));
  final nextTag = after.indexOf('<');
  if (nextTag > 0) {
    final text = _cleanLabel(after.substring(0, nextTag));
    if (text.isNotEmpty) {
      return text;
    }
  }
  // 形如 <label><input ...>名称</label> 或 <li>名称<input ...></li>
  final afterStripped = _cleanLabel(
    after.substring(0, after.indexOf('</label>') > 0 ? after.indexOf('</label>') : (nextTag > 0 ? after.length : 60)),
  );
  if (afterStripped.isNotEmpty && afterStripped.length <= 12) {
    return afterStripped;
  }
  final before = html.substring((start - 160).clamp(0, start), start);
  final lastGt = before.lastIndexOf('>');
  final text = _cleanLabel(before.substring(lastGt + 1));
  if (text.isNotEmpty && text.length <= 12) {
    return text;
  }
  return '';
}

String _cleanLabel(String raw) {
  return raw
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll(RegExp(r'[\s\u00a0]+'), '')
      .trim();
}

/// 往上找最近的分组标题，用于把标签归类。
String _groupBefore(String html, int offset) {
  final before = html.substring((offset - 800).clamp(0, offset), offset);
  final matches = RegExp(
    r'class="[^"]*(?:group|title|tag-name)[^"]*"[^>]*>([^<]{1,14})<',
    caseSensitive: false,
  ).allMatches(before).toList();
  if (matches.isEmpty) {
    return '';
  }
  return _cleanLabel(matches.last.group(1) ?? '');
}

List<FilterOption> _dedupe(List<FilterOption> items) {
  final seen = <String>{};
  return [
    for (final item in items)
      if (seen.add(item.value)) item,
  ];
}

List<FilterTag> _dedupeTags(List<FilterTag> items) {
  final seen = <String>{};
  return [
    for (final item in items)
      if (seen.add(item.id)) item,
  ];
}

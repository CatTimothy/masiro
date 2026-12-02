import 'package:masiro/data/repository/model/novel_filter.dart';

/// 从「所有小说」页 HTML 里解析筛选表单。
///
/// 站点是 JS 渲染的，但筛选用的 `<input>`（带 class 与 value）本来就在 HTML 里，
/// 因此直接读它们的 value 与相邻文字即可，不用猜参数取值。
NovelFilterOptions parseNovelFilterOptions(String html) {
  final statuses = <FilterOption>[];
  final orders = <FilterOption>[];
  final tags = <FilterTag>[];

  // 形如 <input ... class="ck-t" ... value="12" ...>末日/废土
  final inputPattern = RegExp(
    r'<input([^>]*)>([^<]{0,40})',
    multiLine: true,
    caseSensitive: false,
  );

  String attr(String raw, String name) {
    final m = RegExp('$name\\s*=\\s*"([^"]*)"', caseSensitive: false)
        .firstMatch(raw);
    return m?.group(1) ?? '';
  }

  for (final match in inputPattern.allMatches(html)) {
    final raw = match.group(1) ?? '';
    final classes = attr(raw, 'class').split(RegExp(r'\s+'));
    final value = attr(raw, 'value');
    final label = _cleanLabel(match.group(2) ?? '');
    if (value.isEmpty || label.isEmpty) {
      continue;
    }

    if (classes.contains('ck-t')) {
      tags.add(
        FilterTag(
          id: value,
          name: label,
          group: _groupOfLabel(html, match.start),
        ),
      );
    } else if (classes.contains('tag-status')) {
      statuses.add(FilterOption(value: value, label: label));
    } else if (classes.any((c) => c.contains('order'))) {
      orders.add(FilterOption(value: value, label: label));
    }
  }

  return NovelFilterOptions(
    statuses: _dedupe(statuses),
    orders: _dedupe(orders),
    tags: _dedupeTags(tags),
  );
}

String _cleanLabel(String raw) {
  return raw
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll(RegExp(r'[\s\u00a0]+'), '')
      .trim();
}

/// 用最近的「分组标题」给标签归类；解析不到就归到「其他」。
String _groupOfLabel(String html, int offset) {
  final before = html.substring(offset > 600 ? offset - 600 : 0, offset);
  final matches = RegExp(r'class="[^"]*group[^"]*"[^>]*>([^<]{1,12})<',
          caseSensitive: false)
      .allMatches(before)
      .toList();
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

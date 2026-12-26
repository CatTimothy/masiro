import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

/// 排行榜中的一行。
class RankingEntry {
  const RankingEntry({
    required this.name,
    required this.metricLabel,
    required this.metricValue,
    required this.href,
  });

  final String name;
  final String metricLabel;
  final String metricValue;
  final String href;
}

/// 排行榜中的一个榜单区块。
class RankingSection {
  const RankingSection({
    required this.title,
    this.note = '',
    required this.entries,
  });

  final String title;
  final String note;
  final List<RankingEntry> entries;
}

/// 排行榜页面中的一个标签。
class RankingTab {
  const RankingTab({
    required this.title,
    this.note = '',
    required this.sections,
  });

  final String title;
  final String note;
  final List<RankingSection> sections;
}

class RankingPage {
  const RankingPage({required this.tabs});

  final List<RankingTab> tabs;
}

RankingPage parseRankingPage(String html) {
  final document = html_parser.parse(html);
  final tabTitles = <String>[
    for (final tab in document.querySelectorAll('.layui-tab-title li'))
      if (_clean(tab.text).isNotEmpty) _clean(tab.text),
  ];
  var tabNodes = document.querySelectorAll('.layui-tab-item');
  if (tabNodes.isEmpty) {
    tabNodes = <Element>[document.documentElement!];
  }
  final tabs = <RankingTab>[];
  for (var i = 0; i < tabNodes.length; i++) {
    final tabNode = tabNodes[i];
    final tabTitle = i < tabTitles.length ? tabTitles[i] : '';
    final cards = tabNode.querySelectorAll('.card');
    final sections = <RankingSection>[];
    var tabNote = '';
    final container = tabNode.querySelector('.fr') ?? tabNode;
    for (final node in container.nodes) {
      if (node is Element && node.classes.contains('card')) {
        break;
      }
      final text = _clean(node.text ?? '');
      if (text.isNotEmpty && tabNote.isEmpty) {
        tabNote = text;
      }
    }
    for (final card in cards) {
      final title = _clean(
        card.querySelector('.card-head')?.text ??
            card.querySelector('.card-header')?.text ??
            '',
      );
      final entries = _entries(card);
      if (title.isEmpty && entries.isEmpty) {
        continue;
      }
      sections.add(
        RankingSection(
          title: title.isEmpty ? tabTitle : title,
          note: tabNote,
          entries: entries,
        ),
      );
    }
    if (sections.isNotEmpty) {
      tabs.add(
        RankingTab(
          title: tabTitle.isEmpty ? '排行榜' : tabTitle,
          note: tabNote,
          sections: sections,
        ),
      );
    }
  }
  if (tabs.isEmpty) {
    final entries = _entries(document.documentElement!);
    tabs.add(
      RankingTab(
        title: '排行榜',
        sections: <RankingSection>[
          RankingSection(title: '排行榜', entries: entries),
        ],
      ),
    );
  }
  return RankingPage(tabs: tabs);
}

List<RankingEntry> _entries(Element card) {
  final entries = <RankingEntry>[];
  final seen = <String>{};
  for (final anchor in card.querySelectorAll('a')) {
    final href = (anchor.attributes['href'] ?? '').trim();
    final name = _clean(anchor.text);
    if (href.isEmpty || name.isEmpty) {
      continue;
    }
    final metric = _metricFor(anchor, card);
    if (metric == null) {
      continue;
    }
    if (!seen.add('$href|$name|${metric.text}')) {
      continue;
    }
    final parsed = _splitMetric(_clean(metric.text));
    if (parsed == null) {
      continue;
    }
    entries.add(
      RankingEntry(
        name: name,
        metricLabel: parsed.$1,
        metricValue: parsed.$2,
        href: href,
      ),
    );
  }
  return entries;
}

Element? _metricFor(Element anchor, Element card) {
  // 站点当前结构是 <a>…</a><span class="rank-nums">…</span>。
  Element? sibling = anchor.nextElementSibling;
  while (sibling != null) {
    if (sibling.classes.contains('rank-nums')) {
      return sibling;
    }
    if (sibling.localName == 'a') {
      break;
    }
    sibling = sibling.nextElementSibling;
  }
  // 兼容行被包在 <li>/<div> 中的版本。
  Element? parent = anchor.parent;
  while (parent != null && parent != card) {
    final nums = parent.querySelectorAll('.rank-nums');
    if (nums.length == 1) {
      return nums.first;
    }
    if (nums.length > 1) {
      break;
    }
    parent = parent.parent;
  }
  return null;
}

(String, String)? _splitMetric(String text) {
  final match = RegExp(r'^(.+?)\s*[:：]\s*(.+)$').firstMatch(text);
  if (match == null) {
    return null;
  }
  final label = match.group(1)!.trim();
  final value = match.group(2)!.trim();
  if (label.isEmpty || value.isEmpty) {
    return null;
  }
  return (label, value);
}

String _clean(String value) =>
    value.replaceAll('\u00a0', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

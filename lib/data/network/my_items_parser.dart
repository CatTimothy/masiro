import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

class MyItemSortOption {
  const MyItemSortOption({required this.value, required this.label});

  final String value;
  final String label;
}

class MyItem {
  const MyItem({
    required this.id,
    required this.type,
    required this.name,
    required this.description,
    required this.quantity,
    required this.rarity,
    required this.tabIndex,
    required this.canUse,
  });

  final int id;
  final int type;
  final String name;
  final String description;
  final int quantity;
  final int rarity;
  final int tabIndex;
  final bool canUse;

  MyItem copyWith({int? quantity}) {
    return MyItem(
      id: id,
      type: type,
      name: name,
      description: description,
      quantity: quantity ?? this.quantity,
      rarity: rarity,
      tabIndex: tabIndex,
      canUse: canUse,
    );
  }
}

class MyItemsPage {
  const MyItemsPage({
    required this.csrfToken,
    required this.tabs,
    required this.items,
    required this.sortOptions,
  });

  final String csrfToken;
  final List<String> tabs;
  final List<MyItem> items;
  final List<MyItemSortOption> sortOptions;
}

MyItemsPage parseMyItemsPage(String html) {
  final document = html_parser.parse(html);
  final csrf =
      document.querySelector('input[name="_token"]')?.attributes['value'] ??
          document
              .querySelector('meta[name="csrf-token"]')
              ?.attributes['content'] ??
          '';
  final tabs = <String>[];
  for (final tab in document.querySelectorAll('.layui-tab-title li')) {
    final text = _clean(tab.text);
    if (text.isNotEmpty) {
      tabs.add(text);
    }
  }
  final items = <MyItem>[];
  final tabNodes = document.querySelectorAll('.layui-tab-item');
  for (var tabIndex = 0; tabIndex < tabNodes.length; tabIndex++) {
    final tabNode = tabNodes[tabIndex];
    for (final card in tabNode.querySelectorAll('.layui-card')) {
      final button = card.querySelector('button[onclick*="useItem"]');
      final rawId = card.attributes['data-id'] ??
          button?.attributes['data-id'] ??
          _idFromClass(card.attributes['class'] ?? '');
      final id = int.tryParse(rawId ?? '');
      if (id == null || id <= 0) {
        continue;
      }
      final type = int.tryParse(button?.attributes['data-type'] ?? '') ?? 0;
      final name = _clean(
        card.querySelector('.layui-card-header')?.text ??
            card.attributes['title'] ??
            '',
      );
      final description = _clean(
        card.querySelector('.layui-card-body')?.text ?? '',
      );
      final quantityMatch = RegExp(
        r'数量\s*[:：]\s*(\d+)',
      ).firstMatch(card.text);
      final rarityMatch = RegExp(r'RARITY\s+(\d+)').firstMatch(card.text);
      final rarityClass = card.querySelector('[class^="rare-"]');
      final rarityFromClass = int.tryParse(
            (rarityClass?.attributes['class'] ?? '')
                .split(' ')
                .firstWhere(
                  (name) => name.startsWith('rare-'),
                  orElse: () => '',
                )
                .replaceFirst('rare-', ''),
          ) ??
          0;
      items.add(
        MyItem(
          id: id,
          type: type,
          name: name,
          description: description,
          quantity: int.tryParse(quantityMatch?.group(1) ?? '') ?? 0,
          rarity: int.tryParse(rarityMatch?.group(1) ?? '') ??
              rarityFromClass,
          tabIndex: tabIndex,
          canUse: button != null,
        ),
      );
    }
  }
  final sortOptions = <MyItemSortOption>[];
  final select = document.querySelector('.layui-tab select') ??
      document.querySelector('select');
  for (final option in select?.querySelectorAll('option') ?? const <Element>[]) {
    final value = (option.attributes['value'] ?? '').trim();
    final label = _clean(option.text);
    if (label.isEmpty) {
      continue;
    }
    sortOptions.add(MyItemSortOption(value: value, label: label));
  }
  return MyItemsPage(
    csrfToken: csrf,
    tabs: tabs.isEmpty ? const ['道具', '奖品', '收藏品'] : tabs,
    items: items,
    sortOptions: sortOptions,
  );
}

String _idFromClass(String className) {
  final match = RegExp(r'item-card-(\d+)').firstMatch(className);
  return match?.group(1) ?? '';
}

String _clean(String value) => value.replaceAll(RegExp(r'\s+'), ' ').trim();

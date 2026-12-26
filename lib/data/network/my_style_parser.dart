import 'package:html/parser.dart' as html_parser;

class MyStyleItem {
  const MyStyleItem({
    required this.id,
    required this.styleType,
    required this.active,
    required this.name,
    required this.imageUrl,
    required this.tabIndex,
  });

  final int id;
  final int styleType;
  final bool active;
  final String name;
  final String imageUrl;
  final int tabIndex;
}

class MyStylesPage {
  const MyStylesPage({required this.tabs, required this.styles});

  final List<String> tabs;
  final List<MyStyleItem> styles;
}

MyStylesPage parseMyStylesPage(String html) {
  final document = html_parser.parse(html);
  final tabs = <String>[];
  for (final tab in document.querySelectorAll('.layui-tab-title li')) {
    final text = tab.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isNotEmpty) {
      tabs.add(text);
    }
  }
  final styles = <MyStyleItem>[];
  final tabNodes = document.querySelectorAll('.layui-tab-item');
  for (var tabIndex = 0; tabIndex < tabNodes.length; tabIndex++) {
    final tabNode = tabNodes[tabIndex];
    for (final card in tabNode.querySelectorAll('.style-box .layui-card')) {
      final checkbox = card.querySelector('input.choose-style');
      final rawId =
          checkbox?.attributes['data-id'] ?? card.attributes['data-id'] ?? '';
      final id = int.tryParse(rawId);
      if (id == null || id <= 0) {
        continue;
      }
      final styleType =
          int.tryParse(checkbox?.attributes['data-type'] ?? '') ?? tabIndex + 1;
      final active = checkbox?.attributes.containsKey('checked') ??
          false;
      final name = _clean(
        card.querySelector('.layui-card-header')?.text ??
            card.querySelector('.goods-name')?.text ??
            card.attributes['title'] ??
            card.querySelector('img')?.attributes['alt'] ??
            '',
      );
      final image = card.querySelector('img');
      final imageUrl = _clean(
        image?.attributes['src'] ??
            image?.attributes['data-src'] ??
            image?.attributes['lay-src'] ??
            '',
      );
      styles.add(
        MyStyleItem(
          id: id,
          styleType: styleType,
          active: active,
          name: name,
          imageUrl: imageUrl,
          tabIndex: tabIndex,
        ),
      );
    }
  }
  return MyStylesPage(
    tabs: tabs.isEmpty
        ? const ['导航', '个人中心', '个人信息框', '小说章节页', '论坛首页', '小说列表页']
        : tabs,
    styles: styles,
  );
}

String _clean(String value) => value.replaceAll(RegExp(r'\s+'), ' ').trim();

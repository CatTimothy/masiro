import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:masiro/data/network/site_form_parser.dart';

class GachaDrawButton {
  const GachaDrawButton({
    required this.label,
    required this.gid,
    required this.num,
  });

  final String label;
  final int gid;
  final int num;
}

class GachaPool {
  const GachaPool({
    required this.title,
    required this.balance,
    required this.imageUrl,
    required this.buttons,
  });

  final String title;
  final String balance;
  final String imageUrl;
  final List<GachaDrawButton> buttons;
}

class GachaTab {
  const GachaTab({required this.title, required this.pools});

  final String title;
  final List<GachaPool> pools;
}

class GachaIndexPage {
  const GachaIndexPage({required this.csrfToken, required this.tabs});

  final String csrfToken;
  final List<GachaTab> tabs;
}

class GachaRecordsPage {
  const GachaRecordsPage({
    required this.csrfToken,
    required this.contentHtml,
  });

  final String csrfToken;
  final String contentHtml;

  bool get isEmpty => contentHtml.trim().isEmpty;
}

class WishingPage {
  const WishingPage({
    required this.csrfToken,
    required this.title,
    required this.info,
    required this.imageUrl,
  });

  final String csrfToken;
  final String title;
  final String info;
  final String imageUrl;
}

class WishingRecordsPage {
  const WishingRecordsPage({
    required this.csrfToken,
    required this.contentHtml,
  });

  final String csrfToken;
  final String contentHtml;

  bool get isEmpty => contentHtml.trim().isEmpty;
}

class ShopSortOption {
  const ShopSortOption({required this.value, required this.label});

  final String value;
  final String label;
}

class ShopItem {
  const ShopItem({
    required this.id,
    required this.name,
    required this.seller,
    required this.description,
    required this.memo,
    required this.quantity,
    required this.priceText,
    required this.price,
    required this.imageUrl,
    required this.canBuy,
  });

  final int id;
  final String name;
  final String seller;
  final String description;
  final String memo;
  final int quantity;
  final String priceText;
  final int price;
  final String imageUrl;
  final bool canBuy;
}

class ShopPage {
  const ShopPage({
    required this.csrfToken,
    required this.balance,
    required this.keyword,
    required this.order,
    required this.orders,
    required this.items,
    required this.page,
    required this.totalPages,
    required this.hasMore,
  });

  final String csrfToken;
  final String balance;
  final String keyword;
  final String order;
  final List<ShopSortOption> orders;
  final List<ShopItem> items;
  final int page;
  final int totalPages;
  final bool hasMore;
}

GachaIndexPage parseGachaIndexPage(String html) {
  final document = html_parser.parse(html);
  final tabTitles = <String>[
    for (final tab in document.querySelectorAll('.layui-tab-title li'))
      if (_clean(tab.text).isNotEmpty) _clean(tab.text),
  ];
  final tabNodes = document.querySelectorAll('.layui-tab-item');
  final tabs = <GachaTab>[];
  for (var i = 0; i < tabNodes.length; i++) {
    final tabNode = tabNodes[i];
    final pools = <GachaPool>[];
    for (final box in tabNode.querySelectorAll('.main-box')) {
      final title = _clean(
        box.querySelector('.dc-title')?.text ?? '',
      );
      final balance = _clean(box.querySelector('.yue')?.text ?? '');
      final image = box.querySelector('.dc-pic');
      final imageUrl = _clean(image?.attributes['src'] ?? '');
      final buttons = <GachaDrawButton>[];
      for (final button in box.querySelectorAll('.gasha-post')) {
        final gid = int.tryParse(button.attributes['data-gid'] ?? '');
        final num = int.tryParse(button.attributes['data-num'] ?? '');
        if (gid == null || num == null) {
          continue;
        }
        buttons.add(
          GachaDrawButton(
            label: _clean(button.text),
            gid: gid,
            num: num,
          ),
        );
      }
      if (title.isEmpty && imageUrl.isEmpty && buttons.isEmpty) {
        continue;
      }
      pools.add(
        GachaPool(
          title: title,
          balance: balance,
          imageUrl: imageUrl,
          buttons: buttons,
        ),
      );
    }
    tabs.add(
      GachaTab(
        title: i < tabTitles.length ? tabTitles[i] : '蛋池',
        pools: pools,
      ),
    );
  }
  return GachaIndexPage(
    csrfToken: parseSiteCsrfToken(html) ?? '',
    tabs: tabs,
  );
}

GachaRecordsPage parseGachaRecordsPage(String html) {
  final document = html_parser.parse(html);
  final box = document.querySelector('.main-box .bx');
  return GachaRecordsPage(
    csrfToken: parseSiteCsrfToken(html) ?? '',
    contentHtml: box?.innerHtml.trim() ?? '',
  );
}

WishingPage parseWishingPage(String html) {
  final document = html_parser.parse(html);
  final image = document.querySelector('.wishing-pond-img img');
  return WishingPage(
    csrfToken: parseSiteCsrfToken(html) ?? '',
    title: _clean(document.querySelector('.wishing-pond-title')?.text ?? ''),
    info: _clean(document.querySelector('.wishing-pond-info')?.text ?? ''),
    imageUrl: _clean(image?.attributes['src'] ?? ''),
  );
}

WishingRecordsPage parseWishingRecordsPage(String html) {
  final document = html_parser.parse(html);
  final box = document.querySelector('.main-box .bx');
  return WishingRecordsPage(
    csrfToken: parseSiteCsrfToken(html) ?? '',
    contentHtml: box?.innerHtml.trim() ?? '',
  );
}

ShopPage parseShopPage(String html) {
  final document = html_parser.parse(html);
  final money = _clean(document.querySelector('.money')?.text ?? '');
  final balance = RegExp(r'余额\s*[:：]\s*(\d+)').firstMatch(money)?.group(1) ??
      RegExp(r'(\d+)').firstMatch(money)?.group(1) ??
      '';
  final keyword = (document.querySelector('input.keyword')?.attributes['value'] ?? '')
      .trim();
  final orderSelect = document.querySelector('select.order');
  final order = (orderSelect?.attributes['data-value'] ??
          _selectedOrder(orderSelect) ??
          '')
      .trim();
  final orders = <ShopSortOption>[];
  for (final option in orderSelect?.querySelectorAll('option') ?? const <Element>[]) {
    final value = option.attributes['value'] ?? '';
    final label = _clean(option.text);
    if (value.isEmpty || label.isEmpty) {
      continue;
    }
    orders.add(ShopSortOption(value: value, label: label));
  }
  final items = <ShopItem>[];
  for (final card in document.querySelectorAll('.item-shop-box .layui-card')) {
    final name = _clean(
      card.querySelector('.goods-name')?.text ??
          card.querySelector('.layui-card-header')?.attributes['title'] ??
          '',
    );
    final idText =
        card.querySelector('.btn_buy')?.attributes['data-id'] ?? '';
    final id = int.tryParse(idText);
    if (id == null || id <= 0) {
      continue;
    }
    final seller = _clean(card.querySelector('.user-info')?.text ?? '');
    final description = _clean(card.querySelector('.description')?.text ?? '');
    var memo = _clean(card.querySelector('.memo')?.text ?? '');
    memo = memo.replaceFirst(RegExp(r'^卖方留言\s*[:：]\s*'), '').trim();
    final image = card.querySelector('.description img');
    final imageUrl = _clean(image?.attributes['src'] ?? '');
    final info = _clean(card.querySelector('.price-info')?.text ?? '');
    final quantity = int.tryParse(
          RegExp(r'数量\s*[:：]\s*(\d+)').firstMatch(info)?.group(1) ?? '',
        ) ??
        0;
    final priceText = RegExp(r'价格\s*[:：]\s*(.+)$')
            .firstMatch(info)
            ?.group(1)
            ?.trim() ??
        '';
    final price = int.tryParse(
          card.querySelector('.btn_buy')?.attributes['data-price'] ?? '',
        ) ??
        0;
    final button = card.querySelector('.btn_buy');
    items.add(
      ShopItem(
        id: id,
        name: name,
        seller: seller,
        description: description,
        memo: memo,
        quantity: quantity,
        priceText: priceText,
        price: price,
        imageUrl: imageUrl,
        canBuy: button != null,
      ),
    );
  }
  final pagination = document.querySelector('.pagination');
  final currentPage = int.tryParse(
        _clean(pagination?.querySelector('li.active')?.text ?? ''),
      ) ??
      1;
  var totalPages = currentPage;
  var hasMore = false;
  for (final link in pagination?.querySelectorAll('a.page-link') ?? const <Element>[]) {
    final href = link.attributes['href'] ?? '';
    final query = Uri.tryParse(href)?.queryParameters ?? const <String, String>{};
    final page = int.tryParse(query['page'] ?? '') ?? 0;
    if (page > totalPages) {
      totalPages = page;
    }
    if (link.attributes['rel'] == 'next') {
      hasMore = true;
      if (page > 0) {
        totalPages = totalPages < page ? page : totalPages;
      }
    }
  }
  if (currentPage >= totalPages) {
    hasMore = false;
  }
  return ShopPage(
    csrfToken: parseSiteCsrfToken(html) ?? '',
    balance: balance,
    keyword: keyword,
    order: order,
    orders: orders,
    items: items,
    page: currentPage,
    totalPages: totalPages,
    hasMore: hasMore,
  );
}

String? _selectedOrder(Element? select) {
  if (select == null) {
    return null;
  }
  for (final option in select.querySelectorAll('option')) {
    if (option.attributes.containsKey('selected')) {
      final value = (option.attributes['value'] ?? '').trim();
      return value.isEmpty ? null : value;
    }
  }
  return null;
}

String _clean(String value) =>
    value.replaceAll('\u00a0', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

class GachaDrawResult {
  const GachaDrawResult({
    required this.code,
    required this.message,
    required this.money,
    required this.html,
  });

  final int code;
  final String message;
  final String money;
  final String html;

  factory GachaDrawResult.fromJson(Map<String, dynamic> json) {
    return GachaDrawResult(
      code: _jsonInt(json['code']),
      message: '${json['msg'] ?? ''}',
      money: '${json['money'] ?? ''}',
      html: '${json['html'] ?? ''}',
    );
  }
}

class WishingActionResult {
  const WishingActionResult({
    required this.code,
    required this.message,
    required this.color,
    required this.name,
    required this.fortuneId,
  });

  final int code;
  final String message;
  final String color;
  final String name;
  final String fortuneId;

  factory WishingActionResult.fromJson(Map<String, dynamic> json) {
    return WishingActionResult(
      code: _jsonInt(json['code']),
      message: '${json['msg'] ?? ''}',
      color: '${json['color'] ?? ''}',
      name: '${json['name'] ?? ''}',
      fortuneId: '${json['fortune_result'] ?? ''}',
    );
  }
}

class ShopActionResult {
  const ShopActionResult({required this.code, required this.message});

  final int code;
  final String message;

  factory ShopActionResult.fromJson(Map<String, dynamic> json) {
    return ShopActionResult(
      code: _jsonInt(json['code']),
      message: '${json['msg'] ?? ''}',
    );
  }
}

int _jsonInt(Object? value) {
  if (value is int) {
    return value;
  }
  return int.tryParse('${value ?? ''}') ?? 0;
}

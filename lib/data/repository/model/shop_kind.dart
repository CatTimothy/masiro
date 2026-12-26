enum ShopKind {
  item(label: '道具商城', endpoint: 'itemShopIndex'),
  style(label: '样式商城', endpoint: 'styleShopIndex');

  const ShopKind({required this.label, required this.endpoint});

  final String label;
  final String endpoint;

  String get url => 'https://masiro.me/admin/$endpoint';

  String get referer => url;
}

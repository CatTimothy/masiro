import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/my_items_parser.dart';

void main() {
  test('我的物品解析标签、卡片和排序', () {
    const html = '''
<div class="layui-tab">
  <ul class="layui-tab-title"><li>道具</li><li>奖品</li></ul>
  <div class="layui-tab-content">
    <div class="layui-tab-item">
      <div class="layui-card item-card-1155637">
        <div class="layui-card-header" title="金币+1券">金币+1券</div>
        <div class="layui-card-body">使用后可以获得一枚崭新的真白币。</div>
        <span class="layui-card-footer">
          <span class="num item-num-1155637">数量:1</span>
          <span>RARITY 1<span class="rare-1"></span></span>
          <button data-id="1155637" data-type="1" onclick="useItem(this)">全部使用</button>
        </span>
      </div>
    </div>
    <div class="layui-tab-item">
      <div class="layui-card" data-id="1083472">
        <div class="layui-card-header">Cera女神的祝福</div>
        <div class="layui-card-body">祝福</div>
        <span class="layui-card-footer"><span>数量:1</span><span>RARITY 5</span></span>
      </div>
    </div>
  </div>
</div>
<select><option value="0">最近获得</option><option value="1">最早获得</option></select>
<input type="hidden" name="_token" value="token">
''';
    final page = parseMyItemsPage(html);
    expect(page.tabs, ['道具', '奖品']);
    expect(page.csrfToken, 'token');
    expect(page.items.length, 2);
    final first = page.items.first;
    expect(first.id, 1155637);
    expect(first.type, 1);
    expect(first.quantity, 1);
    expect(first.rarity, 1);
    expect(first.canUse, isTrue);
    final second = page.items.last;
    expect(second.id, 1083472);
    expect(second.tabIndex, 1);
    expect(second.canUse, isFalse);
    expect(page.sortOptions.length, 2);
  });
}

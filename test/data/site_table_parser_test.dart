import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/site_table_parser.dart';

void main() {
  test('空表格的占位行不算数据行', () {
    const html = '''
<div class="content-header"><h1>权限申请</h1></div>
<table class="table table-hover">
  <thead><tr><th>角色</th><th>申请人</th><th>操作</th></tr></thead>
  <tbody><tr><td colspan="3"></td></tr></tbody>
</table>
''';
    final page = parseSiteTablePage(html, fallbackTitle: '权限申请');
    expect(page.headers, ['角色', '申请人', '操作']);
    expect(page.rows, isEmpty);
  });

  test('正常表格行和修改价格按钮会被解析', () {
    const html = '''
<table class="table table-hover">
  <thead><tr><th>商品名</th><th>价格</th><th>操作</th></tr></thead>
  <tbody>
    <tr>
      <td>金币+1券</td><td>100</td>
      <td><button class="edit-price" data-id="7" data-csrf="token"></button></td>
    </tr>
  </tbody>
</table>
''';
    final page = parseSiteTablePage(html, fallbackTitle: '道具拍卖');
    expect(page.rows, hasLength(1));
    expect(page.rows.single.cells['商品名'], '金币+1券');
    expect(page.rows.single.editPriceId, 7);
    expect(page.rows.single.editPriceCsrf, 'token');
  });
}

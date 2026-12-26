import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/ranking_parser.dart';

void main() {
  test('解析排行榜标签、区块和行内指标', () {
    const html = '''
    <ul class="layui-tab-title"><li class="layui-this">总榜</li><li>月榜</li></ul>
    <div class="layui-tab-content">
      <div class="layui-tab-item layui-show">
        <div class="fr">
          <div class="card">
            <div class="card-head">总更新字数排行</div>
            <a href="/admin/novelView?novel_id=1"><span>  第一本</span></a>
            <span class="rank-nums">字数:12345</span>
            <a href="/admin/novelView?novel_id=2"><span>  第二本</span></a>
            <span class="rank-nums">字数:6789</span>
          </div>
        </div>
      </div>
      <div class="layui-tab-item">
        <div class="fr">
          <div class="card">
            <div class="card-head">近期评论排行</div>
            <a href="/admin/novelView?novel_id=3">第三本</a>
            <span class="rank-nums">近期评论数:567</span>
          </div>
        </div>
      </div>
    </div>
    ''';
    final page = parseRankingPage(html);
    expect(page.tabs.map((tab) => tab.title), ['总榜', '月榜']);
    expect(page.tabs.first.sections.single.title, '总更新字数排行');
    expect(page.tabs.first.sections.single.entries.length, 2);
    expect(page.tabs.first.sections.single.entries.first.name, '第一本');
    expect(page.tabs.first.sections.single.entries.first.metricLabel, '字数');
    expect(page.tabs.first.sections.single.entries.first.metricValue, '12345');
    expect(page.tabs.last.sections.single.entries.single.metricLabel, '近期评论数');
  });
}

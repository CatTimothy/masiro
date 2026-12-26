/// 排行榜类型。endpoint 是站点 /admin/ 下的页面路径。
enum RankingCategory {
  novel(label: '小说排行', endpoint: 'novelRank'),
  forum(label: '论坛排行', endpoint: 'forumRank'),
  translator(label: '翻译排行', endpoint: 'translatorRank'),
  author(label: '作者排行', endpoint: 'authorRank'),
  idol(label: '爱抖露榜', endpoint: 'aidoruRank'),
  tycoon(label: '土豪榜', endpoint: 'tuhaoRank'),
  negative(label: '负豪榜', endpoint: 'fuhaoRank'),
  battle(label: '战斗榜', endpoint: 'guguRank');

  const RankingCategory({required this.label, required this.endpoint});

  final String label;
  final String endpoint;

  String get url => 'https://masiro.me/admin/$endpoint';

  static RankingCategory? fromEndpoint(String value) {
    for (final category in values) {
      if (category.endpoint == value || category.url == value) {
        return category;
      }
    }
    return null;
  }
}

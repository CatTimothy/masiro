import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/favorites_order.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';

Novel _novel(int id, {String title = '', String? updated}) => Novel(
      id: id,
      title: title,
      brief: '',
      rank: 0,
      coverImg: '',
      author: null,
      lastUpdated: null,
      lastUpdatedTime: updated,
      lvLimit: 0,
    );

void main() {
  final novels = [
    _novel(1, title: 'C', updated: '2026-01-01 00:00:00'),
    _novel(2, title: 'A', updated: '2026-03-01 00:00:00'),
    _novel(3, title: 'B'),
    _novel(4, title: 'D', updated: '2026-02-01 00:00:00'),
  ];
  final readAt = {3: DateTime(2026, 5), 1: DateTime(2026, 4)};

  List<int> ids({
    FavoritesSort sort = FavoritesSort.recentRead,
    FavoritesFilter filter = FavoritesFilter.all,
  }) =>
      arrangeFavorites(novels, readAt: readAt, sort: sort, filter: filter)
          .map((novel) => novel.id)
          .toList();

  test('默认按最近阅读，没读过的保持站点顺序排在后面', () {
    expect(ids(), [3, 1, 2, 4]);
  });

  test('按更新时间 / 书名 / 站点顺序', () {
    expect(ids(sort: FavoritesSort.updated), [2, 4, 1, 3]);
    expect(ids(sort: FavoritesSort.title), [2, 3, 1, 4]);
    expect(ids(sort: FavoritesSort.site), [1, 2, 3, 4]);
  });

  test('读过 / 没读过筛选', () {
    expect(ids(filter: FavoritesFilter.read), [3, 1]);
    expect(ids(filter: FavoritesFilter.unread), [2, 4]);
  });

  test('筛选面板的条件在本机过滤：类型、状态、标签与排序', () {
    Novel novel(
      int id, {
      required bool original,
      required String status,
      required String tags,
      required int words,
      required int collections,
      required String updated,
    }) =>
        Novel.fromCacheJson({
          'id': id,
          'title': '$id',
          'isOriginal': original,
          'status': status,
          'tags': tags,
          'words': words,
          'collections': collections,
          'lastUpdatedTime': updated,
        });
    final favorites = [
      novel(
        1,
        original: false,
        status: '0',
        tags: '7,百合,1,7,11,校园,1,11',
        words: 10,
        collections: 300,
        updated: '2026-01-01',
      ),
      novel(
        2,
        original: true,
        status: '1',
        tags: '7,百合,2,7,40,VR/游戏,2,40',
        words: 30,
        collections: 100,
        updated: '2026-02-01',
      ),
      novel(
        3,
        original: true,
        status: '0',
        tags: '',
        words: 20,
        collections: 200,
        updated: '2026-03-01',
      ),
    ];
    expect(favorites[0].tagsById, {'7': '百合', '11': '校园'});
    expect(favorites[1].tagsById, {'7': '百合', '40': 'VR/游戏'});
    // 新字段随快照保存。
    expect(Novel.fromCacheJson(favorites[1].toCacheJson()), favorites[1]);

    List<int> filtered(NovelFilter filter) =>
        filterFavorites(favorites, filter).map((novel) => novel.id).toList();
    expect(filtered(NovelFilter.none), [1, 2, 3]);
    expect(filtered(const NovelFilter(original: true)), [2, 3]);
    expect(filtered(const NovelFilter(original: false)), [1]);
    expect(
      filtered(const NovelFilter(status: NovelFilter.statusCompleted)),
      [2],
    );
    expect(filtered(const NovelFilter(tags: {'7'})), [1, 2]);
    expect(filtered(const NovelFilter(tags: {'7', '11'})), [1]);
    List<int> sorted(FavoritesSort sort) =>
        arrangeFavorites(favorites, readAt: const {}, sort: sort)
            .map((novel) => novel.id)
            .toList();
    expect(sorted(FavoritesSort.updated), [3, 2, 1]);
    expect(sorted(FavoritesSort.collections), [1, 3, 2]);
    expect(sorted(FavoritesSort.words), [2, 3, 1]);
  });
}

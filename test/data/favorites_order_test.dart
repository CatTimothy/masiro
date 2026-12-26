import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/favorites_order.dart';
import 'package:masiro/data/repository/model/novel.dart';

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
}

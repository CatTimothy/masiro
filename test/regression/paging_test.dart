import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/misc/paging.dart';

void main() {
  group('collectAllPages（收藏分页回归）', () {
    test('多页时保留第 1 页并按顺序合并后续页面', () async {
      final requested = <int>[];
      final result = await collectAllPages<String>((page) async {
        requested.add(page);
        return (['p$page'], 3);
      });
      expect(result, ['p1', 'p2', 'p3']);
      expect(requested, [1, 2, 3]);
    });

    test('只有 1 页时只请求一次', () async {
      final requested = <int>[];
      final result = await collectAllPages<int>((page) async {
        requested.add(page);
        return ([1, 2], 1);
      });
      expect(result, [1, 2]);
      expect(requested, [1]);
    });

    test('总页数为 0 时返回第 1 页数据且不再请求', () async {
      final requested = <int>[];
      final result = await collectAllPages<int>((page) async {
        requested.add(page);
        return (<int>[], 0);
      });
      expect(result, isEmpty);
      expect(requested, [1]);
    });
  });
}

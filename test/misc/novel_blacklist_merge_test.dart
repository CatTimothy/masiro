import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/novel_blacklist_store.dart';

Map<String, dynamic> entry(
  int id, {
  required int updatedAt,
  bool deleted = false,
}) {
  return <String, dynamic>{
    'novelId': id,
    'title': '小说$id',
    'coverUrl': '',
    'author': '',
    'blockedAt': 1,
    'updatedAt': updatedAt,
    'deleted': deleted,
  };
}

List<Map<String, dynamic>> parse(String raw) {
  return (jsonDecode(raw) as List)
      .map((item) => Map<String, dynamic>.from(item as Map))
      .toList();
}

void main() {
  test('黑名单合并按更新时间取较新条目', () {
    final local = jsonEncode([entry(1, updatedAt: 100), entry(2, updatedAt: 100)]);
    final remote = jsonEncode([entry(1, updatedAt: 200), entry(2, updatedAt: 50)]);
    final merged = parse(NovelBlacklistStore.mergeRaw(local, remote));
    expect(merged.length, 2);
    expect(merged.firstWhere((e) => e['novelId'] == 1)['updatedAt'], 200);
    expect(merged.firstWhere((e) => e['novelId'] == 2)['updatedAt'], 100);
  });

  test('取消屏蔽的墓碑不会被旧设备重新复活', () {
    final local = jsonEncode([
      entry(3, updatedAt: 100, deleted: true),
    ]);
    final remote = jsonEncode([entry(3, updatedAt: 50)]);
    final merged = parse(NovelBlacklistStore.mergeRaw(local, remote));
    expect(merged.single['deleted'], true);
  });
}

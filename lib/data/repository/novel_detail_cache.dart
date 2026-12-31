import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 一份存在本机的小说详情。
class CachedNovelDetail {
  const CachedNovelDetail({required this.detail, required this.savedAt});

  final NovelDetail detail;
  final DateTime savedAt;
}

/// 小说详情的本机缓存：`<support>/novel_details/<novelId>.json`。
///
/// 打开过的详情页都会存一份，断网时仍能查看；下载过的小说长期保留，
/// 其余只留最近的 [maxEntries] 本。不参与 WebDAV 同步。
class NovelDetailCacheStore {
  NovelDetailCacheStore({this.maxEntries = 200});

  static final NovelDetailCacheStore instance = NovelDetailCacheStore();

  final int maxEntries;

  /// 写入排队，避免同一本小说的临时文件互相覆盖。
  Future<void> _writes = Future<void>.value();

  Future<Directory> _directory() async {
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, 'novel_details'));
  }

  Future<File> _file(int novelId) async =>
      File(p.join((await _directory()).path, '$novelId.json'));

  Future<bool> exists(int novelId) async => (await _file(novelId)).exists();

  /// 读取缓存；没有或已损坏时返回 `null`。
  ///
  /// 收藏状态和阅读进度属于某个账号，[userId] 不同时不沿用。
  Future<CachedNovelDetail?> load(int novelId, {required int userId}) async {
    try {
      final file = await _file(novelId);
      if (!await file.exists()) {
        return null;
      }
      final json = jsonDecode(await file.readAsString());
      if (json is! Map<String, dynamic>) {
        return null;
      }
      final savedAt = DateTime.tryParse('${json['savedAt']}');
      final rawDetail = json['detail'];
      if (savedAt == null || rawDetail is! Map<String, dynamic>) {
        return null;
      }
      var detail = NovelDetail.fromCacheJson(rawDetail);
      if (json['userId'] != userId) {
        detail = detail.copyWith(
          header: detail.header.copyWith(isFavorite: false),
          lastReadChapterId: 0,
        );
      }
      return CachedNovelDetail(detail: detail, savedAt: savedAt);
    } catch (error) {
      debugPrint('novel detail cache read failed: $error');
      return null;
    }
  }

  /// 保存详情。[keepIds] 是下载过的小说，清理旧缓存时跳过。
  Future<void> save(
    int novelId,
    NovelDetail detail, {
    required int userId,
    Set<int> keepIds = const {},
  }) {
    final write = _writes.then((_) async {
      final file = await _file(novelId);
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(
        jsonEncode({
          'userId': userId,
          'savedAt': DateTime.now().toIso8601String(),
          'detail': detail.toCacheJson(),
        }),
        flush: true,
      );
      await tmp.rename(file.path);
      await _prune(file.parent, {...keepIds, novelId});
    });
    _writes = write.catchError((Object _) {});
    return write;
  }

  /// 清空缓存，[keepIds] 里的小说除外。
  Future<void> clear({Set<int> keepIds = const {}}) {
    final write = _writes.then((_) async {
      final directory = await _directory();
      if (!await directory.exists()) {
        return;
      }
      if (keepIds.isEmpty) {
        await directory.delete(recursive: true);
        return;
      }
      await for (final entity in directory.list()) {
        final id = int.tryParse(p.basenameWithoutExtension(entity.path));
        if (!keepIds.contains(id)) {
          await entity.delete(recursive: true);
        }
      }
    });
    _writes = write.catchError((Object _) {});
    return write;
  }

  Future<void> _prune(Directory directory, Set<int> keepIds) async {
    final files = <({File file, DateTime modified})>[];
    await for (final entity in directory.list()) {
      final id = int.tryParse(p.basenameWithoutExtension(entity.path));
      if (entity is File && id != null && !keepIds.contains(id)) {
        files.add((file: entity, modified: (await entity.stat()).modified));
      }
    }
    if (files.length <= maxEntries) {
      return;
    }
    files.sort((a, b) => b.modified.compareTo(a.modified));
    for (final entry in files.skip(maxEntries)) {
      await entry.file.delete();
    }
  }
}

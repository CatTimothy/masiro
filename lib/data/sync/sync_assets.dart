import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:masiro/data/sync/sync_crypto.dart';

/// 大资源（字体/纸张）按块上传，避免一个持续几分钟的 18MB PUT 被服务端或
/// 移动网络中途掐断。块是内容寻址的，重试时已经上传的块会跳过。
const int syncAssetChunkSize = 512 * 1024;

String syncAssetChunkName(String hash, int index) {
  return 'asset_$hash.part${index.toString().padLeft(4, '0')}';
}

/// 在 Isolate 里把快照中的文件字节抽出来，加密后切成块。
///
/// 返回的 `snapshot` 中 files 条目不再带 bytes/bytesGzip，只带资源元数据。
/// 旧版本客户端会跳过这些条目但继续同步其它数据；新版下载时再拼回字节。
Map<String, dynamic> prepareSnapshotAssets(
  Map<String, dynamic> snapshot,
  String password,
) {
  final files = snapshot['files'];
  if (files is! List) {
    return <String, dynamic>{
      'snapshot': snapshot,
      'assets': const <Map<String, dynamic>>[],
    };
  }
  final assets = <Map<String, dynamic>>[];
  for (final item in files) {
    if (item is! Map) {
      continue;
    }
    final field = item['bytes'] is String
        ? 'bytes'
        : item['bytesGzip'] is String
            ? 'bytesGzip'
            : null;
    if (field == null) {
      continue;
    }
    final transfer = base64Decode(item[field] as String);
    final hash = sha256.convert(transfer).toString();
    final encrypted = SyncCrypto.encryptBytes(
      Uint8List.fromList(transfer),
      password,
    );
    final chunks = <Uint8List>[];
    for (var offset = 0; offset < encrypted.length; offset += syncAssetChunkSize) {
      final end = math.min(offset + syncAssetChunkSize, encrypted.length);
      chunks.add(Uint8List.fromList(encrypted.sublist(offset, end)));
    }
    item.remove('bytes');
    item.remove('bytesGzip');
    item['assetHash'] = hash;
    item['assetChunks'] = chunks.length;
    item['assetGzip'] = field == 'bytesGzip';
    item['assetBytes'] = transfer.length;
    assets.add(<String, dynamic>{
      'hash': hash,
      'chunks': chunks,
    });
  }
  return <String, dynamic>{
    'snapshot': snapshot,
    'assets': assets,
  };
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:masiro/misc/log.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('masiro-log-test');
  });

  tearDown(() async {
    if (directory.existsSync()) {
      await directory.delete(recursive: true);
    }
  });

  test('写入后可以读出日志内容', () async {
    final store = LogStore(directory);
    final logger = Logger(output: MultiOutput([store]));

    logger.i('hello world');
    await store.dispose();

    expect(store.read(), contains('hello world'));
  });

  test('清空后不再返回旧日志', () async {
    final store = LogStore(directory);
    final logger = Logger(output: MultiOutput([store]));

    logger.i('before clear');
    await store.dispose();

    await store.clear();

    expect(store.read(), isEmpty);
    await store.dispose();
  });

  test('删除超过保留期的旧日志文件', () async {
    final oldFile = File(p.join(directory.path, 'app-2000-01-01.log'));
    await oldFile.writeAsString('old');

    final store = LogStore(directory);
    await store.dispose();

    expect(oldFile.existsSync(), isFalse);
  });
}

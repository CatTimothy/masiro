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

  test('本次运行缓冲包含刚写入的日志', () async {
    final store = LogStore(directory);
    final logger = Logger(output: MultiOutput([store]));

    logger.i('session line');

    expect(store.sessionLog, contains('session line'));
    expect(store.sessionLineCount, greaterThan(0));
  });

  test('按天删除只删除选中的日期', () async {
    final store = LogStore(directory);
    final logger = Logger(output: MultiOutput([store]));
    logger.i('today');

    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final yesterdayFile = File(
      p.join(directory.path, 'app-${formatLogDate(yesterday)}.log'),
    );
    await yesterdayFile.writeAsString('yesterday');

    expect(store.days().length, 2);
    await store.deleteDays([yesterday]);

    expect(store.days().length, 1);
    expect(yesterdayFile.existsSync(), isFalse);
    expect(store.sessionLog, contains('today'));
  });

  test('清空所有日志会同时清掉本次运行缓冲', () async {
    final store = LogStore(directory);
    final logger = Logger(output: MultiOutput([store]));
    logger.i('before clear all');

    await store.clearAll();

    expect(store.sessionLog, isEmpty);
    expect(store.days(), isEmpty);
  });

  test('release 包也会写日志（logger 必须用 ProductionFilter）', () async {
    final store = LogStore(directory);
    final logger = createAppLogger(fileOutput: store, verbose: false);

    logger.i('release line');

    expect(store.sessionLog, contains('release line'));
    // logger 默认的 DevelopmentFilter 在 release 下会丢弃全部日志，
    // 这里把实现锁死，避免日志页在正式包里又变空。
    expect(appLogFilter(), isA<ProductionFilter>());
    expect(store.readDay(DateTime.now()), contains('release line'));
  });
}

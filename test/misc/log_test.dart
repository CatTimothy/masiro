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

  test('日志文件里不带 ANSI 颜色码，且带时间戳', () async {
    final store = LogStore(directory);
    final logger = createAppLogger(fileOutput: store, verbose: false);

    logger.i('clean line');

    final content = store.sessionLog;
    expect(content, contains('clean line'));
    // ESC 控制字符不能出现（否则手机上显示成方框 / [38;5;12m）
    expect(content.contains('\x1B'), isFalse);
    expect(content, isNot(contains('[38;5;')));
    // 必须有 HH:mm:ss 形式的时间戳
    expect(RegExp(r'\d{2}:\d{2}:\d{2}').hasMatch(content), isTrue);
  });

  test('stripAnsi 能清掉历史日志里的颜色码', () {
    const raw = '\x1B[38;5;12m│ hello\x1B[0m';
    expect(stripAnsi(raw), '│ hello');
  });

  test('日志格式没有画框线条，且是单行', () async {
    final store = LogStore(directory);
    final logger = createAppLogger(fileOutput: store, verbose: false);

    logger.i('plain line');

    final firstLine = store.sessionLog.split('\n').first;
    expect(firstLine, contains('plain line'));
    expect(RegExp(r'^\d{2}:\d{2}:\d{2}\.\d{3} I ').hasMatch(firstLine), isTrue);
    for (final box in ['┌', '└', '│', '├', '┄', '─']) {
      expect(store.sessionLog.contains(box), isFalse, reason: '不应出现画框字符 $box');
    }
  });

  test('daySizeInBytes 随写入增长', () {
    final store = LogStore(directory);
    final logger = createAppLogger(fileOutput: store, verbose: false);
    final before = store.daySizeInBytes(DateTime.now());

    logger.i('size grows');

    expect(store.daySizeInBytes(DateTime.now()), greaterThan(before));
  });
}

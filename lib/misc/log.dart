import 'dart:io';

import 'package:logger/logger.dart';
import 'package:path/path.dart' as p;

/// Number of days that log files are kept before being deleted.
const logRetentionDays = 7;

/// Maximum number of lines kept for the current run, so a very chatty session
/// cannot grow the in-memory buffer without bound.
const maxSessionLogLines = 20000;

/// Prefix of every log file name. Keep it in sync with [_logFileName].
const _logFilePrefix = 'app-';

final _logFilePattern = RegExp(r'^app-(\d{4})-(\d{2})-(\d{2})\.log$');

String _twoDigits(int value) => value.toString().padLeft(2, '0');

/// Formats a date as `YYYY-MM-DD`, the same shape used in file names.
String formatLogDate(DateTime date) {
  return '${date.year.toString().padLeft(4, '0')}-'
      '${_twoDigits(date.month)}-${_twoDigits(date.day)}';
}

String _logFileName(DateTime date) {
  return '$_logFilePrefix${formatLogDate(date)}.log';
}

/// Returns the date encoded in a log file name, or [DateTime.fromMillisecondsSinceEpoch]
/// with `0` when the name does not match the expected format.
DateTime _logFileDate(String fileName) {
  final match = _logFilePattern.firstMatch(fileName);
  if (match == null) {
    return DateTime.fromMillisecondsSinceEpoch(0);
  }
  return DateTime(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  );
}

bool _isSameDay(DateTime a, DateTime b) {
  return a.year == b.year && a.month == b.month && a.day == b.day;
}

/// 去掉 ANSI 颜色/控制转义序列。
///
/// 旧版本把带颜色的输出原样写进了文件，历史日志里会残留 `ESC[38;5;12m`
/// 这类片段（在手机上显示成方框）。读取与导出时统一清掉。
String stripAnsi(String input) {
  return input.replaceAll(RegExp(r'\x1B\[[0-9;]*[A-Za-z]'), '');
}

/// One day of logs, as listed in the log history page.
class LogDay {
  const LogDay({
    required this.date,
    required this.path,
    required this.sizeInBytes,
  });

  final DateTime date;
  final String path;
  final int sizeInBytes;

  /// Stable identifier (`YYYY-MM-DD`) used as list key and selection key.
  String get id => formatLogDate(date);
}

/// 简洁的单行日志格式：`19:06:41.353 I 真白萌 started.`
///
/// 不用 `PrettyPrinter`：它默认会画 ┌│└ 的边框，一条日志占七八行横线，
/// 在手机上几乎全是噪音。
class PlainLogPrinter extends LogPrinter {
  const PlainLogPrinter();

  static const _levelLabels = <Level, String>{
    Level.trace: 'V',
    Level.debug: 'D',
    Level.info: 'I',
    Level.warning: 'W',
    Level.error: 'E',
    Level.fatal: 'F',
    Level.wtf: 'X',
  };

  @override
  List<String> format(LogEvent event) {
    final time = event.time;
    final stamp = '${_twoDigits(time.hour)}:${_twoDigits(time.minute)}'
        ':${_twoDigits(time.second)}.'
        '${time.millisecond.toString().padLeft(3, '0')}';
    final level = _levelLabels[event.level] ?? '?';
    final lines = <String>['$stamp $level ${event.message}'];

    final error = event.error;
    if (error != null) {
      lines.add('    error: $error');
    }
    final stackTrace = event.stackTrace;
    if (stackTrace != null && event.level.index >= Level.warning.index) {
      for (final line in stackTrace.toString().trimRight().split('\n')) {
        lines.add('    $line');
      }
    }
    return lines;
  }
}

/// 应用日志的过滤器。
///
/// **必须用 [ProductionFilter]**：`logger` 默认的 `DevelopmentFilter` 只在
/// debug 下放行，release 包里会丢弃**全部**日志（见其源码注释
/// "In release mode ALL logs are omitted"），表现就是正式版日志页永远空白。
LogFilter appLogFilter() => ProductionFilter();

/// 构建应用使用的 [Logger]：控制台 + 按天文件双输出。
///
/// [verbose] 为 true 时输出 debug 级别（开发期），否则从 info 起。
Logger createAppLogger({
  required LogOutput fileOutput,
  required bool verbose,
}) {
  return Logger(
    filter: appLogFilter(),
    level: verbose ? Level.debug : Level.info,
    // 关掉 ANSI 颜色：否则颜色码会被原样写进日志文件，
    // 显示成 "[38;5;12m" 和一串方块（ESC 控制字符）。
    // 打开时间戳，并去掉每个事件的调用栈，日志才可读。
    printer: const PlainLogPrinter(),
    output: MultiOutput([ConsoleOutput(), fileOutput]),
  );
}

/// Writes log events to a daily rotated file and keeps the current run in
/// memory, so users can export logs and attach them to bug reports.
///
/// Logs are stored as `<directory>/app-YYYY-MM-DD.log`. Files older than
/// [logRetentionDays] are deleted when the store is created and whenever the
/// current day changes.
///
/// Each event is appended and the file handle closed synchronously, so a crash
/// cannot lose the lines logged right before it. Opening a file per event is
/// fine here because application logs are low volume.
class LogStore extends LogOutput {
  LogStore(this.directory) {
    _currentDate = DateTime.now();
    _deleteExpiredFiles(_currentDate!);
  }

  /// Directory that holds the log files.
  final Directory directory;

  DateTime? _currentDate;

  final List<String> _sessionLines = [];

  /// Everything logged since this process started, newest line last.
  ///
  /// This is what the "current run" tab shows; it survives even when the
  /// process dies while writing to disk.
  String get sessionLog => _sessionLines.join('\n');

  /// Number of lines logged in this run.
  int get sessionLineCount => _sessionLines.length;

  @override
  void output(OutputEvent event) {
    final now = DateTime.now();
    final currentDate = _currentDate;
    if (currentDate == null || !_isSameDay(currentDate, now)) {
      _currentDate = now;
      _deleteExpiredFiles(now);
    }

    for (final line in event.lines) {
      _sessionLines.add(line);
      if (_sessionLines.length > maxSessionLogLines) {
        _sessionLines.removeAt(0);
      }
    }

    // 同步追加（不 fsync）：进程崩溃不会丢，只有断电才可能丢。
    try {
      File(p.join(directory.path, _logFileName(now))).writeAsStringSync(
        '${event.lines.join('\n')}\n',
        mode: FileMode.append,
      );
    } catch (_) {
      // 日志写不进去也不能让应用崩溃。
    }
  }

  void _deleteExpiredFiles(DateTime now) {
    final threshold = now.subtract(const Duration(days: logRetentionDays));
    for (final file in _listFiles()) {
      if (_logFileDate(p.basename(file.path)).isBefore(threshold)) {
        try {
          file.deleteSync();
        } catch (_) {
          // Best effort: the file may be locked.
        }
      }
    }
  }

  List<File> _listFiles() {
    if (!directory.existsSync()) {
      return const [];
    }
    final files = directory
        .listSync()
        .whereType<File>()
        .where((file) => p.basename(file.path).startsWith(_logFilePrefix))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    return files;
  }

  /// Days that have logs on disk, newest first.
  List<LogDay> days() {
    final result = <LogDay>[];
    for (final file in _listFiles()) {
      final size = file.lengthSync();
      if (size == 0) {
        continue;
      }
      result.add(
        LogDay(
          date: _logFileDate(p.basename(file.path)),
          path: file.path,
          sizeInBytes: size,
        ),
      );
    }
    return result.reversed.toList();
  }

  /// Content of a single day, or an empty string when it does not exist.
  String readDay(DateTime date) {
    final file = File(p.join(directory.path, _logFileName(date)));
    if (!file.existsSync()) {
      return '';
    }
    return stripAnsi(file.readAsStringSync());
  }

  /// 某一天日志文件的字节数（不存在时为 0），用于增量刷新判断。
  int daySizeInBytes(DateTime date) {
    final file = File(p.join(directory.path, _logFileName(date)));
    return file.existsSync() ? file.lengthSync() : 0;
  }

  /// Paths of all log files, in chronological order.
  List<String> filePaths() {
    return _listFiles().map((file) => file.path).toList();
  }

  /// Reads the most recent log content, capped at [maxBytes] bytes.
  String read({int maxBytes = 256 * 1024}) {
    final buffer = StringBuffer();
    for (final file in _listFiles()) {
      buffer.write(file.readAsStringSync());
    }
    final content = stripAnsi(buffer.toString());
    if (content.length <= maxBytes) {
      return content;
    }
    return content.substring(content.length - maxBytes);
  }

  /// Text used by share/export: the given days, or every stored day when
  /// [dates] is omitted.
  String exportText({Iterable<DateTime>? dates}) {
    final targets = dates?.toList() ??
        _listFiles().map((file) => _logFileDate(p.basename(file.path))).toList();
    final buffer = StringBuffer();
    for (final date in targets) {
      buffer.writeln('===== ${formatLogDate(date)} =====');
      buffer.write(readDay(date));
      buffer.writeln();
    }
    return buffer.toString();
  }

  /// Deletes the given days. Logging keeps working afterwards because the next
  /// event simply appends to a fresh file.
  Future<void> deleteDays(Iterable<DateTime> dates) async {
    final targets = dates.map(_logFileName).toSet();
    for (final file in _listFiles()) {
      if (!targets.contains(p.basename(file.path))) {
        continue;
      }
      await _deleteQuietly(file);
    }
  }

  /// Deletes every log file and the current run buffer.
  Future<void> clearAll() async {
    await clear();
    _sessionLines.clear();
  }

  /// Deletes every log file.
  Future<void> clear() async {
    _currentDate = DateTime.now();
    for (final file in _listFiles()) {
      await _deleteQuietly(file);
    }
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      await file.delete();
    } catch (_) {
      // Best effort: the file may be locked.
    }
  }

  /// Kept for API compatibility; writes are synchronous so there is nothing to
  /// flush here.
  Future<void> dispose() async {}
}

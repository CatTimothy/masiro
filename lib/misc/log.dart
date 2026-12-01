import 'dart:async';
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

/// Writes log events to a daily rotated file and keeps the current run in
/// memory, so users can export logs and attach them to bug reports.
///
/// Logs are stored as `<directory>/app-YYYY-MM-DD.log`. Files older than
/// [logRetentionDays] are deleted when the store is created and whenever the
/// current day changes.
///
/// Every event is flushed immediately: if the app crashes, the file already
/// contains everything logged up to the crash.
class LogStore extends LogOutput {
  LogStore(this.directory) {
    _ensureSink(DateTime.now());
  }

  /// Directory that holds the log files.
  final Directory directory;

  IOSink? _sink;
  DateTime? _sinkDate;

  final List<String> _sessionLines = [];

  /// Everything logged since this process started, newest line last.
  ///
  /// This is what the "current run" tab shows; it survives even when the
  /// process dies before the sink is closed.
  String get sessionLog => _sessionLines.join('\n');

  /// Number of lines logged in this run.
  int get sessionLineCount => _sessionLines.length;

  @override
  void output(OutputEvent event) {
    final now = DateTime.now();
    _ensureSink(now);
    for (final line in event.lines) {
      _sessionLines.add(line);
      if (_sessionLines.length > maxSessionLogLines) {
        _sessionLines.removeAt(0);
      }
    }
    final sink = _sink;
    if (sink == null) {
      return;
    }
    for (final line in event.lines) {
      sink.writeln(line);
    }
    // Flush eagerly so a crash cannot lose the lines right before it.
    unawaited(sink.flush());
  }

  void _ensureSink(DateTime date) {
    final sinkDate = _sinkDate;
    if (_sink != null && sinkDate != null && _isSameDay(sinkDate, date)) {
      return;
    }
    final previous = _sink;
    _sinkDate = date;
    _sink = File(p.join(directory.path, _logFileName(date))).openWrite(
      mode: FileMode.append,
    );
    unawaited(previous?.close());
    _deleteExpiredFiles(date);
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
    return file.readAsStringSync();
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
    final content = buffer.toString();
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

  /// Deletes the given days. The day currently being written is recreated
  /// right away so logging keeps working.
  Future<void> deleteDays(Iterable<DateTime> dates) async {
    final targets = dates.map(_logFileName).toSet();
    for (final file in _listFiles()) {
      final name = p.basename(file.path);
      if (!targets.contains(name)) {
        continue;
      }
      final sinkDate = _sinkDate;
      if (sinkDate != null && name == _logFileName(sinkDate)) {
        await _sink?.close();
        _sink = null;
        await _deleteQuietly(file);
        _ensureSink(DateTime.now());
      } else {
        await _deleteQuietly(file);
      }
    }
  }

  /// Deletes every log file and the current run buffer.
  Future<void> clearAll() async {
    await clear();
    _sessionLines.clear();
  }

  /// Deletes every log file. The next log line starts a fresh file.
  Future<void> clear() async {
    await _sink?.close();
    _sink = null;
    _sinkDate = null;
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

  /// Flushes and closes the current log file.
  Future<void> dispose() async {
    await _sink?.close();
    _sink = null;
    _sinkDate = null;
  }
}

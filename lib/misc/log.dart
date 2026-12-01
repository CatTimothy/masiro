import 'dart:async';
import 'dart:io';

import 'package:logger/logger.dart';
import 'package:path/path.dart' as p;

/// Number of days that log files are kept before being deleted.
const logRetentionDays = 7;

/// Prefix of every log file name. Keep it in sync with [_logFileName].
const _logFilePrefix = 'app-';

final _logFilePattern = RegExp(r'^app-(\d{4})-(\d{2})-(\d{2})\.log$');

String _logFileName(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$_logFilePrefix$year-$month-$day.log';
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

/// Writes log events to a daily rotated file and exposes helpers to read or
/// clear them, so users can export logs and attach them to bug reports.
///
/// Logs are stored as `<directory>/app-YYYY-MM-DD.log`. Files older than
/// [logRetentionDays] are deleted when the store is created and whenever the
/// current day changes.
class LogStore extends LogOutput {
  LogStore(this.directory) {
    _ensureSink(DateTime.now());
  }

  /// Directory that holds the log files.
  final Directory directory;

  IOSink? _sink;
  DateTime? _sinkDate;

  @override
  void output(OutputEvent event) {
    final now = DateTime.now();
    _ensureSink(now);
    final sink = _sink;
    if (sink == null) {
      return;
    }
    for (final line in event.lines) {
      sink.writeln(line);
    }
  }

  void _ensureSink(DateTime date) {
    final sinkDate = _sinkDate;
    if (_sink != null && sinkDate != null && _isSameDay(sinkDate, date)) {
      return;
    }
    final previous = _sink;
    _sinkDate = date;
    _sink = File(p.join(directory.path, _logFileName(date)))
        .openWrite(mode: FileMode.append);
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

  /// Deletes every log file and starts a fresh one.
  Future<void> clear() async {
    await _sink?.close();
    _sink = null;
    _sinkDate = null;
    for (final file in _listFiles()) {
      try {
        await file.delete();
      } catch (_) {
        // Best effort.
      }
    }
    _ensureSink(DateTime.now());
  }

  /// Flushes and closes the current log file.
  Future<void> dispose() async {
    await _sink?.close();
    _sink = null;
    _sinkDate = null;
  }
}

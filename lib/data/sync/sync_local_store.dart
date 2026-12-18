import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

const Object _unset = Object();

/// 本机同步状态。不属于 WebDAV 快照，也不进手动备份。
class SyncState {
  const SyncState({
    this.version = 0,
    this.pendingChanges = false,
    this.deviceId = '',
    this.pendingPublishFileName,
    this.pendingPublishVersion,
    this.lastSyncAt,
    this.lastError,
  });

  final int version;
  final bool pendingChanges;
  final String deviceId;

  /// 上传前先写入的发布会话。若 PUT 响应丢失，下次同步可识别“其实已经上传”。
  final String? pendingPublishFileName;
  final int? pendingPublishVersion;
  final DateTime? lastSyncAt;
  final String? lastError;

  SyncState copyWith({
    int? version,
    bool? pendingChanges,
    String? deviceId,
    Object? pendingPublishFileName = _unset,
    Object? pendingPublishVersion = _unset,
    Object? lastSyncAt = _unset,
    Object? lastError = _unset,
  }) {
    return SyncState(
      version: version ?? this.version,
      pendingChanges: pendingChanges ?? this.pendingChanges,
      deviceId: deviceId ?? this.deviceId,
      pendingPublishFileName: pendingPublishFileName == _unset
          ? this.pendingPublishFileName
          : pendingPublishFileName as String?,
      pendingPublishVersion: pendingPublishVersion == _unset
          ? this.pendingPublishVersion
          : pendingPublishVersion as int?,
      lastSyncAt:
          lastSyncAt == _unset ? this.lastSyncAt : lastSyncAt as DateTime?,
      lastError: lastError == _unset ? this.lastError : lastError as String?,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'version': version,
        'pendingChanges': pendingChanges,
        'deviceId': deviceId,
        'pendingPublishFileName': pendingPublishFileName,
        'pendingPublishVersion': pendingPublishVersion,
        'lastSyncAt': lastSyncAt?.toUtc().toIso8601String(),
        'lastError': lastError,
      };

  factory SyncState.fromJson(Map<String, dynamic> json) {
    return SyncState(
      version: _asInt(json['version']) ?? 0,
      pendingChanges: json['pendingChanges'] == true,
      deviceId: '${json['deviceId'] ?? ''}',
      pendingPublishFileName: _asString(json['pendingPublishFileName']),
      pendingPublishVersion: _asInt(json['pendingPublishVersion']),
      lastSyncAt: DateTime.tryParse('${json['lastSyncAt'] ?? ''}')?.toUtc(),
      lastError: _asString(json['lastError']),
    );
  }
}

/// 单次同步/检查/恢复的日志。只保存在本机。
class SyncLogEntry {
  const SyncLogEntry({
    required this.time,
    required this.action,
    required this.trigger,
    required this.direction,
    required this.success,
    this.fileName,
    this.version,
    this.platform,
    this.bytes,
    this.durationMs,
    this.error,
  });

  final DateTime time;
  final String action;
  final String trigger;
  final String direction;
  final bool success;
  final String? fileName;
  final int? version;
  final String? platform;
  final int? bytes;
  final int? durationMs;
  final String? error;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'time': time.toUtc().toIso8601String(),
        'action': action,
        'trigger': trigger,
        'direction': direction,
        'success': success,
        'fileName': fileName,
        'version': version,
        'platform': platform,
        'bytes': bytes,
        'durationMs': durationMs,
        'error': error,
      };

  factory SyncLogEntry.fromJson(Map<String, dynamic> json) {
    return SyncLogEntry(
      time: DateTime.tryParse('${json['time'] ?? ''}')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      action: '${json['action'] ?? 'sync'}',
      trigger: '${json['trigger'] ?? 'unknown'}',
      direction: '${json['direction'] ?? 'unknown'}',
      success: json['success'] == true,
      fileName: _asString(json['fileName']),
      version: _asInt(json['version']),
      platform: _asString(json['platform']),
      bytes: _asInt(json['bytes']),
      durationMs: _asInt(json['durationMs']),
      error: _asString(json['error']),
    );
  }
}

class SyncLocalStore {
  SyncLocalStore({Directory? directory}) : _directory = directory;

  static const int maxLogEntries = 100;
  static const String _stateFileName = 'webdav_sync_state.json';
  static const String _logsFileName = 'webdav_sync_logs.json';

  final Directory? _directory;

  Future<Directory> _supportDirectory() async {
    final injected = _directory;
    if (injected != null) {
      await injected.create(recursive: true);
      return injected;
    }
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return dir;
  }

  Future<File> _file(String name) async {
    final dir = await _supportDirectory();
    return File(p.join(dir.path, name));
  }

  Future<SyncState> loadState() async {
    final file = await _file(_stateFileName);
    try {
      if (await file.exists()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map) {
          final state = SyncState.fromJson(
            Map<String, dynamic>.from(decoded),
          );
          if (state.deviceId.isNotEmpty) {
            return state;
          }
          return state.copyWith(deviceId: _newDeviceId());
        }
      }
    } catch (_) {
      // 损坏的状态文件不能连带卡住同步；等待下一次写入重建。
    }
    return SyncState(deviceId: _newDeviceId());
  }

  Future<void> saveState(SyncState state) async {
    final file = await _file(_stateFileName);
    await file.writeAsString(jsonEncode(state.toJson()));
  }

  Future<List<SyncLogEntry>> loadLogs() async {
    final file = await _file(_logsFileName);
    try {
      if (!await file.exists()) {
        return const <SyncLogEntry>[];
      }
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) {
        return const <SyncLogEntry>[];
      }
      return decoded
          .whereType<Map>()
          .map((item) => SyncLogEntry.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (_) {
      return const <SyncLogEntry>[];
    }
  }

  Future<void> addLog(SyncLogEntry entry) async {
    final logs = await loadLogs();
    final next = <SyncLogEntry>[entry, ...logs];
    if (next.length > maxLogEntries) {
      next.removeRange(maxLogEntries, next.length);
    }
    final file = await _file(_logsFileName);
    await file.writeAsString(
      jsonEncode(next.map((item) => item.toJson()).toList()),
    );
  }

  Future<void> clearLogs() async {
    final file = await _file(_logsFileName);
    if (await file.exists()) {
      await file.writeAsString('[]');
    }
  }

  static String _newDeviceId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }
}

int? _asInt(dynamic value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse('$value');
}

String? _asString(dynamic value) {
  if (value == null) {
    return null;
  }
  final text = '$value';
  return text.isEmpty ? null : text;
}

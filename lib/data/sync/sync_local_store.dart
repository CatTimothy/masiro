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
    this.pendingPublishSize,
    this.lastSyncAt,
    this.lastLocalChangeAt,
    this.lastError,
  });

  final int version;
  final bool pendingChanges;
  final String deviceId;

  /// 上传前先写入的发布会话。若 PUT 响应丢失，下次同步可识别“其实已经上传”。
  final String? pendingPublishFileName;
  final int? pendingPublishVersion;

  /// 发布前记录的本地快照字节数，用于识别服务器上同名但被截断的文件。
  final int? pendingPublishSize;
  final DateTime? lastSyncAt;

  /// 本机最后一次产生可同步数据修改的时间；远端快照应用不会更新它。
  final DateTime? lastLocalChangeAt;
  final String? lastError;

  SyncState copyWith({
    int? version,
    bool? pendingChanges,
    String? deviceId,
    Object? pendingPublishFileName = _unset,
    Object? pendingPublishVersion = _unset,
    Object? pendingPublishSize = _unset,
    Object? lastSyncAt = _unset,
    Object? lastLocalChangeAt = _unset,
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
      pendingPublishSize: pendingPublishSize == _unset
          ? this.pendingPublishSize
          : pendingPublishSize as int?,
      lastSyncAt:
          lastSyncAt == _unset ? this.lastSyncAt : lastSyncAt as DateTime?,
      lastLocalChangeAt: lastLocalChangeAt == _unset
          ? this.lastLocalChangeAt
          : lastLocalChangeAt as DateTime?,
      lastError: lastError == _unset ? this.lastError : lastError as String?,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'version': version,
        'pendingChanges': pendingChanges,
        'deviceId': deviceId,
        'pendingPublishFileName': pendingPublishFileName,
        'pendingPublishVersion': pendingPublishVersion,
        'pendingPublishSize': pendingPublishSize,
        'lastSyncAt': lastSyncAt?.toUtc().toIso8601String(),
        'lastLocalChangeAt': lastLocalChangeAt?.toUtc().toIso8601String(),
        'lastError': lastError,
      };

  factory SyncState.fromJson(Map<String, dynamic> json) {
    return SyncState(
      version: _asInt(json['version']) ?? 0,
      pendingChanges: json['pendingChanges'] == true,
      deviceId: '${json['deviceId'] ?? ''}',
      pendingPublishFileName: _asString(json['pendingPublishFileName']),
      pendingPublishVersion: _asInt(json['pendingPublishVersion']),
      pendingPublishSize: _asInt(json['pendingPublishSize']),
      lastSyncAt: DateTime.tryParse('${json['lastSyncAt'] ?? ''}')?.toUtc(),
      lastLocalChangeAt:
          DateTime.tryParse('${json['lastLocalChangeAt'] ?? ''}')?.toUtc(),
      lastError: _asString(json['lastError']),
    );
  }
}

/// 单次同步过程按状态记录的日志。只保存在本机。
///
/// 日志不保存 WebDAV 地址、账号、密码、同步密码、Cookie 或账号列表；
/// 失败只记录错误类别名称，避免服务端原始响应泄露敏感内容。
class SyncLogEntry {
  const SyncLogEntry({
    required this.time,
    required this.action,
    required this.trigger,
    required this.direction,
    required this.success,
    this.state = 'result',
    this.fileName,
    this.version,
    this.platform,
    this.bytes,
    this.durationMs,
    this.remoteCount,
    this.itemCount,
    this.localVersion,
    this.remoteVersion,
    this.mode,
    this.category,
    this.errorKind,
  });

  final DateTime time;
  final String action;
  final String trigger;
  final String direction;
  final bool success;

  /// 这条日志捕捉到的同步状态，例如 checking/downloading/uploaded。
  final String state;
  final String? fileName;
  final int? version;
  final String? platform;
  final int? bytes;
  final int? durationMs;
  final int? remoteCount;
  final int? itemCount;
  final int? localVersion;
  final int? remoteVersion;
  final String? mode;
  final String? category;

  /// SyncFailureKind.name；不会保存原始错误文本。
  final String? errorKind;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'time': time.toUtc().toIso8601String(),
        'action': action,
        'trigger': trigger,
        'direction': direction,
        'success': success,
        'state': state,
        'fileName': fileName,
        'version': version,
        'platform': platform,
        'bytes': bytes,
        'durationMs': durationMs,
        'remoteCount': remoteCount,
        'itemCount': itemCount,
        'localVersion': localVersion,
        'remoteVersion': remoteVersion,
        'mode': mode,
        'category': category,
        'errorKind': errorKind,
      };

  factory SyncLogEntry.fromJson(Map<String, dynamic> json) {
    final legacyError = _asString(json['error']);
    return SyncLogEntry(
      time: DateTime.tryParse('${json['time'] ?? ''}')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      action: '${json['action'] ?? 'sync'}',
      trigger: '${json['trigger'] ?? 'unknown'}',
      direction: '${json['direction'] ?? 'unknown'}',
      success: json['success'] == true,
      state: _asString(json['state']) ?? 'result',
      fileName: _asString(json['fileName']),
      version: _asInt(json['version']),
      platform: _asString(json['platform']),
      bytes: _asInt(json['bytes']),
      durationMs: _asInt(json['durationMs']),
      remoteCount: _asInt(json['remoteCount']),
      itemCount: _asInt(json['itemCount']),
      localVersion: _asInt(json['localVersion']),
      remoteVersion: _asInt(json['remoteVersion']),
      mode: _asString(json['mode']),
      category: _asString(json['category']),
      // 旧版本可能把原始错误文本写进 error；加载时丢弃，只保留未知错误类别。
      errorKind: _asString(json['errorKind']) ??
          (legacyError == null ? null : 'unknown'),
    );
  }
}

class SyncLocalStore {
  SyncLocalStore({Directory? directory}) : _directory = directory;

  static const int maxLogEntries = 500;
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
      final maps = decoded
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      final hasLegacyError = maps.any((item) => item['error'] != null);
      final logs = maps.map(SyncLogEntry.fromJson).toList();
      if (hasLegacyError) {
        try {
          await file.writeAsString(
            jsonEncode(logs.map((item) => item.toJson()).toList()),
          );
        } catch (_) {
          // 迁移失败时仍把已脱敏的内存结果交给界面，原始错误不再展示。
        }
      }
      return logs;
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

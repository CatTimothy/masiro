import 'package:masiro/data/sync/sync_types.dart';

/// WebDAV 根目录中的一个同步快照文件。
class RemoteSyncFile {
  const RemoteSyncFile({
    required this.fileName,
    required this.version,
    required this.platform,
    required this.day,
    this.size,
  });

  final String fileName;
  final int version;
  final SyncPlatform platform;

  /// 自 Unix epoch 起的天数（与 VeneraX 文件名一致）。
  final int day;
  final int? size;
}

/// 一次同步应该执行的方向。
enum SyncDirection { upload, download, noop }

/// 自动上传是否应当放弃，因为本机已经落后于远端。
///
/// 与 VeneraX 的自动上传保护对齐：快照是整库 last-writer-wins，若落后设备
/// 把自己的旧数据盖成 `remoteMax + 1`，其他设备会把旧数据当成新版本拉回。
/// 自动上传遇到这种情况必须先下载远端最新版本；只有手动强制上传、本地备份
/// 导入等显式发布动作才允许绕过。
bool shouldSkipStaleUpload({
  required bool force,
  required int localVersion,
  required int remoteMaxVersion,
}) =>
    !force && remoteMaxVersion > localVersion;

/// VeneraX 风格的同步方向决策。
///
/// 远端版本更高时，自动路径一律先下载（[shouldSkipStaleUpload]），即使本机
/// 还有 pending 修改；本机版本不落后且存在 pending 或本地版本更高时才上传。
/// 显式强制上传不经过该函数，直接走上传路径。
SyncDirection decideSyncDirection({
  required bool pendingChanges,
  required bool remoteEmpty,
  required int localVersion,
  required int remoteMaxVersion,
  bool force = false,
}) {
  if (!remoteEmpty &&
      shouldSkipStaleUpload(
        force: force,
        localVersion: localVersion,
        remoteMaxVersion: remoteMaxVersion,
      )) {
    return SyncDirection.download;
  }
  if (pendingChanges || remoteEmpty || localVersion > remoteMaxVersion) {
    return SyncDirection.upload;
  }
  return SyncDirection.noop;
}

/// VeneraX 风格的同步文件名：
/// `{daysSinceEpoch}-{version}.{platform}.masiro`。
class SyncFileNames {
  const SyncFileNames._();

  static const String extension = 'masiro';
  static const String latestFileName = 'latest.$extension';

  static final RegExp _pattern = RegExp(
    r'^(\d+)-(\d+)\.(android|ios|win|macos|linux|ohos)\.masiro$',
  );

  static String build({
    required int version,
    required SyncPlatform platform,
    DateTime? now,
  }) {
    final day = (now ?? DateTime.now())
            .toUtc()
            .millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    return '$day-$version.${platform.wireName}.$extension';
  }

  static RemoteSyncFile? parse(String fileName, {int? size}) {
    final match = _pattern.firstMatch(fileName);
    if (match == null) {
      return null;
    }
    return RemoteSyncFile(
      fileName: fileName,
      day: int.parse(match.group(1)!),
      version: int.parse(match.group(2)!),
      platform: SyncPlatformInfo.fromWireName(match.group(3)),
      size: size,
    );
  }

  static bool isLatest(String fileName) => fileName == latestFileName;

  static int maxVersion(Iterable<RemoteSyncFile> files) {
    var max = 0;
    for (final file in files) {
      if (file.version > max) {
        max = file.version;
      }
    }
    return max;
  }

  static int nextVersion({
    required int localVersion,
    required int remoteMaxVersion,
  }) {
    final base = localVersion > remoteMaxVersion
        ? localVersion
        : remoteMaxVersion;
    return base + 1;
  }

  /// 按平台保留。只返回需要删除的旧快照；`latest` 不在列表里，不会被清理。
  static List<RemoteSyncFile> filesToDelete(
    Iterable<RemoteSyncFile> files, {
    required WebDavRetentionMode mode,
    required int allPlatformsCount,
    required int Function(SyncPlatform platform) perPlatformCount,
  }) {
    final grouped = <SyncPlatform, List<RemoteSyncFile>>{};
    for (final file in files) {
      grouped.putIfAbsent(file.platform, () => <RemoteSyncFile>[]).add(file);
    }
    final delete = <RemoteSyncFile>[];
    for (final entry in grouped.entries) {
      final limit = mode == WebDavRetentionMode.allPlatforms
          ? allPlatformsCount
          : perPlatformCount(entry.key);
      final sorted = List<RemoteSyncFile>.of(entry.value)
        ..sort((a, b) {
          final byVersion = b.version.compareTo(a.version);
          if (byVersion != 0) {
            return byVersion;
          }
          return b.day.compareTo(a.day);
        });
      if (sorted.length > limit) {
        delete.addAll(sorted.sublist(limit));
      }
    }
    return delete;
  }
}

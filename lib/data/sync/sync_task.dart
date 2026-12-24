enum SyncTaskAction {
  sync,
  upload,
  download,
  forceUpload,
  restore,
}

extension SyncTaskActionInfo on SyncTaskAction {
  String get wireName => switch (this) {
        SyncTaskAction.sync => 'sync',
        SyncTaskAction.upload => 'upload',
        SyncTaskAction.download => 'download',
        SyncTaskAction.forceUpload => 'force_upload',
        SyncTaskAction.restore => 'restore',
      };
}

enum SyncTaskStatus { running, completed, failed, canceled }

/// 同步任务。由 SyncService 维护当前和最近任务，供长按任务页/原生卡片展示。
class SyncTask {
  const SyncTask({
    required this.id,
    required this.action,
    required this.trigger,
    required this.status,
    required this.startedAt,
    this.phase = '',
    this.progress,
    this.fileName,
    this.bytes,
    this.error,
    this.finishedAt,
    this.cancelable = true,
  });

  final int id;
  final SyncTaskAction action;
  final String trigger;
  final SyncTaskStatus status;
  final DateTime startedAt;
  final String phase;
  final double? progress;
  final String? fileName;
  final int? bytes;
  final String? error;
  final DateTime? finishedAt;

  /// 是否还允许再次发起取消（取消请求已发出后为 false）。
  final bool cancelable;

  bool get isRunning => status == SyncTaskStatus.running;

  SyncTask copyWith({
    SyncTaskAction? action,
    SyncTaskStatus? status,
    String? phase,
    double? progress,
    String? fileName,
    int? bytes,
    String? error,
    DateTime? finishedAt,
    bool? cancelable,
  }) {
    return SyncTask(
      id: id,
      action: action ?? this.action,
      trigger: trigger,
      status: status ?? this.status,
      startedAt: startedAt,
      phase: phase ?? this.phase,
      progress: progress ?? this.progress,
      fileName: fileName ?? this.fileName,
      bytes: bytes ?? this.bytes,
      error: error ?? this.error,
      finishedAt: finishedAt ?? this.finishedAt,
      cancelable: cancelable ?? this.cancelable,
    );
  }
}

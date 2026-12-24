import 'package:masiro/data/sync/sync_failure.dart';
import 'package:masiro/data/sync/sync_service.dart';
import 'package:masiro/data/sync/sync_task.dart';
import 'package:masiro/data/sync/sync_types.dart';
import 'package:masiro/l10n/app_localizations.dart';

String syncCategoryLabel(AppLocalizations l10n, SyncCategory category) {
  return switch (category) {
    SyncCategory.appSettings => l10n.webDavScopeAppSettings,
    SyncCategory.readerSettings => l10n.webDavScopeReaderSettings,
    SyncCategory.progress => l10n.webDavScopeProgress,
    SyncCategory.readingHistory => l10n.webDavScopeReadingHistory,
    SyncCategory.searchHistory => l10n.webDavScopeSearchHistory,
    SyncCategory.accounts => l10n.webDavScopeAccounts,
    SyncCategory.fonts => l10n.webDavScopeFonts,
    SyncCategory.paper => l10n.webDavScopePaper,
  };
}

String syncCategoryLabelByName(AppLocalizations l10n, String? name) {
  for (final category in SyncCategory.values) {
    if (category.wireName == name) {
      return syncCategoryLabel(l10n, category);
    }
  }
  return name ?? '';
}

String syncIndicatorLabel(AppLocalizations l10n, SyncIndicator indicator) {
  return switch (indicator) {
    SyncIndicator.unconfigured => l10n.webDavNotConfigured,
    SyncIndicator.synced => l10n.webDavSynced,
    SyncIndicator.pending => l10n.webDavPending,
    SyncIndicator.syncing => l10n.webDavSyncing,
    SyncIndicator.error => l10n.webDavSyncFailedShort,
  };
}

String syncFailureMessage(AppLocalizations l10n, SyncFailureKind kind) {
  return switch (kind) {
    SyncFailureKind.notConfigured => l10n.syncErrorNotConfigured,
    SyncFailureKind.auth => l10n.syncErrorAuth,
    SyncFailureKind.forbidden => l10n.syncErrorForbidden,
    SyncFailureKind.notFound => l10n.syncErrorNotFound,
    SyncFailureKind.conflict => l10n.syncErrorConflict,
    SyncFailureKind.methodNotAllowed => l10n.syncErrorMethodNotAllowed,
    SyncFailureKind.insufficientStorage => l10n.syncErrorInsufficientStorage,
    SyncFailureKind.timeout => l10n.syncErrorTimeout,
    SyncFailureKind.network => l10n.syncErrorNetwork,
    SyncFailureKind.protocol => l10n.syncErrorProtocol,
    SyncFailureKind.server => l10n.syncErrorServer,
    SyncFailureKind.canceled => l10n.syncErrorCanceled,
    SyncFailureKind.password => l10n.syncErrorPassword,
    SyncFailureKind.format => l10n.syncErrorFormat,
    SyncFailureKind.unknown => l10n.syncErrorUnknown,
  };
}

String syncFailureKindLabel(AppLocalizations l10n, String? name) {
  return syncFailureMessage(
    l10n,
    syncFailureKindFromName(name) ?? SyncFailureKind.unknown,
  );
}

String syncModeLabel(AppLocalizations l10n, String? mode) {
  return switch (mode) {
    'realtime' => l10n.webDavModeRealtime,
    'dataSaver' => l10n.webDavModeDataSaver,
    'manual' => l10n.webDavModeManual,
    _ => mode ?? '',
  };
}

String syncLogStateLabel(AppLocalizations l10n, String state) {
  return switch (state) {
    'started' => l10n.syncLogStateStarted,
    'scheduled' => l10n.syncLogStateScheduled,
    'pending' => l10n.webDavPending,
    'checking' => l10n.syncPhaseChecking,
    'recovered' => l10n.syncLogStateRecovered,
    'remoteListed' => l10n.syncLogStateRemoteListed,
    'remoteEmpty' => l10n.syncLogStateRemoteEmpty,
    'downloading' => l10n.syncPhaseDownloading,
    'downloaded' => l10n.syncLogStateDownloaded,
    'applying' => l10n.syncPhaseApplying,
    'applied' => l10n.syncLogStateApplied,
    'building' => l10n.syncPhaseBuilding,
    'snapshotBuilt' => l10n.syncLogStateSnapshotBuilt,
    'uploading' => l10n.syncPhaseUploading,
    'publishing' => l10n.syncPhasePublishing,
    'uploaded' => l10n.syncLogStateUploaded,
    'latestUploading' => l10n.syncLogStateLatestUploading,
    'latestUploaded' => l10n.syncLogStateLatestUploaded,
    'latestUploadFailed' => l10n.syncLogStateLatestUploadFailed,
    'pruning' => l10n.syncPhasePruning,
    'pruned' => l10n.syncLogStatePruned,
    'pruneFailed' => l10n.syncLogStatePruneFailed,
    'noop' => l10n.syncPhaseUpToDate,
    'completed' => l10n.syncPhaseCompleted,
    'failed' => l10n.syncPhaseFailed,
    'canceling' => l10n.syncLogStateCanceling,
    'canceled' => l10n.syncLogStateCanceled,
    'tested' => l10n.syncLogStateTested,
    'configured' => l10n.webDavConfigSaved,
    'result' => l10n.syncLogStateResult,
    _ => state,
  };
}

String syncTaskActionLabel(AppLocalizations l10n, SyncTaskAction action) {
  return switch (action) {
    SyncTaskAction.sync => l10n.syncTaskActionSync,
    SyncTaskAction.upload => l10n.syncTaskActionUpload,
    SyncTaskAction.download => l10n.syncTaskActionDownload,
    SyncTaskAction.forceUpload => l10n.syncTaskActionForceUpload,
    SyncTaskAction.restore => l10n.syncTaskActionRestore,
  };
}

String syncTaskStatusLabel(AppLocalizations l10n, SyncTaskStatus status) {
  return switch (status) {
    SyncTaskStatus.running => l10n.syncTaskStatusRunning,
    SyncTaskStatus.completed => l10n.syncTaskStatusCompleted,
    SyncTaskStatus.failed => l10n.syncTaskStatusFailed,
    SyncTaskStatus.canceled => l10n.syncTaskStatusCanceled,
  };
}

String syncTaskPhaseLabel(AppLocalizations l10n, String phase) {
  return switch (phase) {
    'preparing' => l10n.syncPhasePreparing,
    'checking' => l10n.syncPhaseChecking,
    'building' => l10n.syncPhaseBuilding,
    'uploading' => l10n.syncPhaseUploading,
    'publishing' => l10n.syncPhasePublishing,
    'pruning' => l10n.syncPhasePruning,
    'completed' => l10n.syncPhaseCompleted,
    'upToDate' => l10n.syncPhaseUpToDate,
    'downloading' => l10n.syncPhaseDownloading,
    'applying' => l10n.syncPhaseApplying,
    'failed' => l10n.syncPhaseFailed,
    'canceling' => l10n.syncLogStateCanceling,
    'canceled' => l10n.syncTaskStatusCanceled,
    _ => phase,
  };
}

String syncTaskTriggerLabel(AppLocalizations l10n, String trigger) {
  return switch (trigger) {
    'manual' => l10n.syncTaskTriggerManual,
    'startup' => l10n.syncTaskTriggerStartup,
    'resume' => l10n.syncTaskTriggerResume,
    'pause' => l10n.syncTaskTriggerPause,
    'change' => l10n.syncTaskTriggerChange,
    'import' => l10n.syncTaskTriggerImport,
    'force' => l10n.syncTaskTriggerForce,
    'restore' => l10n.syncTaskTriggerRestore,
    'recovery' => l10n.syncTaskTriggerRecovery,
    'config' => l10n.syncTaskTriggerConfig,
    _ => trigger,
  };
}

String syncLogActionLabel(AppLocalizations l10n, String action) {
  return switch (action) {
    'sync' => l10n.syncTaskActionSync,
    'upload' => l10n.syncTaskActionUpload,
    'download' => l10n.syncTaskActionDownload,
    'force_upload' => l10n.syncTaskActionForceUpload,
    'restore' => l10n.syncTaskActionRestore,
    'prune' => l10n.syncLogActionPrune,
    'config' => l10n.syncLogActionConfig,
    _ => action,
  };
}

String syncLogDirectionLabel(AppLocalizations l10n, String direction) {
  return switch (direction) {
    'upload' => l10n.syncLogDirectionUpload,
    'download' => l10n.syncLogDirectionDownload,
    'check' => l10n.syncLogDirectionCheck,
    'delete' => l10n.syncLogDirectionDelete,
    _ => direction,
  };
}

String syncPlatformLabel(AppLocalizations l10n, SyncPlatform platform) {
  return switch (platform) {
    SyncPlatform.unknown => l10n.syncPlatformUnknown,
    SyncPlatform.android => 'Android',
    SyncPlatform.ios => 'iOS',
    SyncPlatform.windows => 'Windows',
    SyncPlatform.macos => 'macOS',
    SyncPlatform.linux => 'Linux',
    SyncPlatform.ohos => 'HarmonyOS',
  };
}

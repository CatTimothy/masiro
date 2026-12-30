import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/data/sync/sync_config.dart';
import 'package:masiro/data/sync/sync_failure.dart';
import 'package:masiro/data/sync/sync_file.dart';
import 'package:masiro/data/sync/sync_local_store.dart';
import 'package:masiro/data/sync/sync_service.dart';
import 'package:masiro/data/sync/sync_task.dart';

class SyncViewState extends Equatable {
  const SyncViewState({
    required this.initialized,
    required this.indicator,
    required this.config,
    required this.localState,
    required this.tasks,
  });

  factory SyncViewState.initial() {
    return const SyncViewState(
      initialized: false,
      indicator: SyncIndicator.unconfigured,
      config: SyncConfig(),
      localState: SyncState(),
      tasks: <SyncTask>[],
    );
  }

  final bool initialized;
  final SyncIndicator indicator;
  final SyncConfig config;
  final SyncState localState;
  final List<SyncTask> tasks;

  bool get isConfigured => config.isConfigured;

  bool get pendingChanges => localState.pendingChanges;

  SyncTask? get activeTask {
    for (final task in tasks) {
      if (task.isRunning) {
        return task;
      }
    }
    return null;
  }

  SyncViewState copyWith({
    bool? initialized,
    SyncIndicator? indicator,
    SyncConfig? config,
    SyncState? localState,
    List<SyncTask>? tasks,
  }) {
    return SyncViewState(
      initialized: initialized ?? this.initialized,
      indicator: indicator ?? this.indicator,
      config: config ?? this.config,
      localState: localState ?? this.localState,
      tasks: tasks ?? this.tasks,
    );
  }

  @override
  List<Object?> get props => <Object?>[
        initialized,
        indicator,
        config,
        localState,
        tasks,
      ];
}

/// 全局同步 Bloc。UI 只通过它操作和监听同步服务。
class SyncCubit extends Cubit<SyncViewState> with WidgetsBindingObserver {
  SyncCubit() : super(SyncViewState.initial()) {
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initialize());
  }

  final SyncService _service = SyncService.instance;
  bool _started = false;

  Future<void> _initialize() async {
    await _service.initialize();
    _service.addListener(_onServiceChanged);
    // 启动同步可能要等网络；先发布已保存的配置，避免界面拿默认配置
    // （实时模式）当成当前配置再存回去。
    _onServiceChanged();
    if (!_started) {
      _started = true;
      await _service.onAppStarted();
    }
    _onServiceChanged();
  }

  void _onServiceChanged() {
    if (isClosed) {
      return;
    }
    emit(
      SyncViewState(
        initialized: true,
        indicator: _service.indicator,
        config: _service.config,
        localState: _service.state,
        tasks: _service.tasks,
      ),
    );
  }

  Stream<SyncFailure> get failures => _service.failures;

  Future<void> reloadConfig() => _service.reloadConfig();

  Future<void> saveConfig(SyncConfig config) => _service.saveConfig(config);

  Future<SyncFailure?> testConnection(SyncConfig config) =>
      _service.testConnection(config);

  Future<void> syncNow() => _service.syncNow();

  void cancelCurrent() => _service.cancelCurrent();

  Future<void> forceUpload() => _service.forceUpload();

  Future<void> restoreRemote(RemoteSyncFile file) =>
      _service.restoreRemote(file);

  Future<List<RemoteSyncFile>> listRemoteSnapshots() =>
      _service.listRemoteSnapshots();

  Future<List<SyncLogEntry>> loadLogs() => _service.loadLogs();

  Future<void> clearLogs() => _service.clearLogs();

  Future<void> afterManualBackupImported() =>
      _service.afterManualBackupImported();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_started) {
      return;
    }
    switch (state) {
      case AppLifecycleState.resumed:
        unawaited(_service.onAppResumed());
      case AppLifecycleState.paused:
        unawaited(_service.onAppPaused());
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        break;
    }
  }

  @override
  Future<void> close() async {
    WidgetsBinding.instance.removeObserver(this);
    _service.removeListener(_onServiceChanged);
    return super.close();
  }
}

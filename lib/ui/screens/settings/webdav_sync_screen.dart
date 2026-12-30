import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/sync_cubit.dart';
import 'package:masiro/data/sync/sync_config.dart';
import 'package:masiro/data/sync/sync_failure.dart';
import 'package:masiro/data/sync/sync_file.dart';
import 'package:masiro/data/sync/sync_service.dart';
import 'package:masiro/data/sync/sync_types.dart';
import 'package:masiro/data/sync/webdav_client.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/sync_l10n.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/webdav_qr_scanner.dart';
import 'package:masiro/misc/webdav_qr_transfer.dart';
import 'package:masiro/ui/screens/settings/webdav_qr_dialog.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

/// 设置页里的完整 WebDAV 同步配置与操作页。
class WebDavSyncScreen extends StatefulWidget {
  const WebDavSyncScreen({super.key});

  @override
  State<WebDavSyncScreen> createState() => _WebDavSyncScreenState();
}

class _WebDavSyncScreenState extends State<WebDavSyncScreen> {
  final _urlController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _syncPasswordController = TextEditingController();

  bool _seeded = false;
  bool _busy = false;
  bool _testSuccess = false;
  SyncFailure? _testFailure;

  WebDavSyncMode _mode = WebDavSyncMode.realtime;
  WebDavRetentionMode _retentionMode = WebDavRetentionMode.allPlatforms;
  int _retentionAll = SyncConfig.defaultRetention;
  Map<SyncPlatform, int> _platformCounts = <SyncPlatform, int>{};
  Set<SyncCategory> _categories = <SyncCategory>{};
  bool _restoreLoginCookies = true;

  /// 同步模式与范围的自动保存串行队列，避免连续切换时旧保存覆盖新状态。
  Future<void> _optionSave = Future<void>.value();

  @override
  void initState() {
    super.initState();
    final state = context.read<SyncCubit>().state;
    _seedFrom(state.config);
    _seeded = state.initialized;
  }

  @override
  void dispose() {
    _urlController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _syncPasswordController.dispose();
    super.dispose();
  }

  void _seedFrom(SyncConfig config) {
    _urlController.text = config.url;
    _usernameController.text = config.username;
    _passwordController.text = config.password;
    _syncPasswordController.text = config.syncPassword;
    _mode = config.mode;
    _retentionMode = config.retentionMode;
    _retentionAll = config.retentionAll;
    _platformCounts = <SyncPlatform, int>{
      for (final platform in SyncPlatform.values)
        if (platform != SyncPlatform.unknown)
          platform: config.retentionFor(platform),
    };
    _categories = Set<SyncCategory>.of(config.enabledCategories);
    _restoreLoginCookies = config.restoreLoginCookies;
  }

  SyncConfig _formConfig() {
    return SyncConfig(
      url: _urlController.text.trim(),
      username: _usernameController.text,
      password: _passwordController.text,
      syncPassword: _syncPasswordController.text,
      mode: _mode,
      retentionMode: _retentionMode,
      retentionAll: _retentionAll,
      retentionPerPlatform: Map<SyncPlatform, int>.of(_platformCounts),
      enabledCategories: Set<SyncCategory>.of(_categories),
      restoreLoginCookies: _restoreLoginCookies,
    );
  }

  bool _validateForm() {
    if (_urlController.text.trim().isEmpty ||
        _syncPasswordController.text.isEmpty) {
      context.localizations().webDavInvalidConfig.toast();
      return false;
    }
    return true;
  }

  Future<void> _test() async {
    if (!_validateForm() || _busy) {
      return;
    }
    setState(() {
      _busy = true;
      _testSuccess = false;
      _testFailure = null;
    });
    SyncFailure? failure;
    try {
      failure = await context.read<SyncCubit>().testConnection(
            _formConfig(),
          );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _testFailure = failure;
      _testSuccess = failure == null;
    });
    final localizations = context.localizations();
    if (failure == null) {
      localizations.webDavTestSuccess.toast();
    } else {
      syncFailureMessage(localizations, failure.kind).toast();
    }
  }

  /// 同步模式和范围选完就保存。模式以前只改界面，离开页面后又变回
  /// 原来的「实时」。连接信息仍要点「保存」才生效。
  void _persistOptions() {
    final cubit = context.read<SyncCubit>();
    _optionSave = _optionSave.then((_) async {
      final next = cubit.state.config.copyWith(
        mode: _mode,
        enabledCategories: Set<SyncCategory>.of(_categories),
        restoreLoginCookies: _restoreLoginCookies,
      );
      try {
        await cubit.saveConfig(next);
      } catch (_) {
        if (mounted) {
          context.localizations().operationFailed.toast();
        }
      }
    });
  }

  Future<void> _save() async {
    if (!_validateForm() || _busy) {
      return;
    }
    setState(() {
      _busy = true;
      _testFailure = null;
      _testSuccess = false;
    });
    try {
      await context.read<SyncCubit>().saveConfig(_formConfig());
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
    if (!mounted) {
      return;
    }
    _seeded = true;
    context.localizations().webDavConfigSaved.toast();
  }

  /// 立即同步：如果表单有未保存修改，先保存当前配置，再按当前配置同步。
  Future<void> _syncNow() async {
    if (_busy) {
      return;
    }
    if (!_validateForm()) {
      return;
    }
    final cubit = context.read<SyncCubit>();
    final localizations = context.localizations();
    final form = _formConfig();
    final dirty = !form.sameAs(cubit.state.config);
    if (dirty) {
      setState(() => _busy = true);
      try {
        await cubit.saveConfig(form);
      } finally {
        if (mounted) {
          setState(() => _busy = false);
        }
      }
      if (!mounted) {
        return;
      }
      _seeded = true;
    }
    final wasSyncing = cubit.state.indicator == SyncIndicator.syncing;
    localizations.webDavSyncing.toast();
    await cubit.syncNow();
    if (!mounted || wasSyncing) {
      return;
    }
    final tasks = cubit.state.tasks;
    if (tasks.isNotEmpty &&
        tasks.first.trigger == 'manual' &&
        tasks.first.phase == 'upToDate') {
      localizations.syncPhaseUpToDate.toast();
    }
  }

  Future<void> _forceUpload() async {
    final localizations = context.localizations();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(localizations.webDavForceUploadTitle),
        content: Text(localizations.webDavForceUploadConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(localizations.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(localizations.confirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await context.read<SyncCubit>().forceUpload();
  }

  Future<void> _restoreRemote() async {
    final localizations = context.localizations();
    final cubit = context.read<SyncCubit>();
    List<RemoteSyncFile> snapshots;
    try {
      snapshots = await cubit.listRemoteSnapshots();
    } catch (error) {
      final failure = _failureFrom(error);
      if (mounted) {
        syncFailureMessage(localizations, failure.kind).toast();
      }
      return;
    }
    if (!mounted) {
      return;
    }
    if (snapshots.isEmpty) {
      localizations.webDavRestoreEmpty.toast();
      return;
    }
    final selected = await showDialog<RemoteSyncFile>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(localizations.webDavRestoreTitle),
        content: SizedBox(
          width: 420,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final snapshot in snapshots)
                ListTile(
                  leading: const Icon(Icons.cloud_download_outlined),
                  title: Text(
                    '${syncPlatformLabel(localizations, snapshot.platform)}'
                    ' · v${snapshot.version}',
                  ),
                  subtitle: Text(snapshot.fileName),
                  onTap: () => Navigator.of(dialogContext).pop(snapshot),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(localizations.cancel),
          ),
        ],
      ),
    );
    if (selected == null || !mounted) {
      return;
    }
    final savedConfig = cubit.state.config;
    final ignored = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(localizations.webDavRestoreConfirmTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              localizations.webDavRestoreConfirm(
                syncPlatformLabel(localizations, selected.platform),
                '${selected.version}',
              ),
            ),
            if (savedConfig.isCategoryEnabled(SyncCategory.accounts)) ...[
              const SizedBox(height: 8),
              Text(
                savedConfig.restoreLoginCookies
                    ? localizations.webDavRestoreLoginProtected
                    : localizations.webDavRestoreLoginDisabled,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(localizations.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(localizations.confirm),
          ),
        ],
      ),
    );
    if (ignored != true || !mounted) {
      return;
    }
    await cubit.restoreRemote(selected);
  }

  SyncFailure _failureFrom(Object error) {
    if (error is WebDavException) {
      return SyncFailure.fromWebDav(error, DateTime.now());
    }
    return SyncFailure.unknown(error, DateTime.now());
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Scaffold(
      appBar: AppBar(title: Text(localizations.webDavSyncTitle)),
      body: SafeArea(
        child: BlocConsumer<SyncCubit, SyncViewState>(
          listener: (context, state) {
          if (!_seeded && state.initialized) {
            _seedFrom(state.config);
            setState(() => _seeded = true);
          }
        },
          builder: (context, state) {
            if (!_seeded) {
              return const Center(child: AppLoadingIndicator());
            }
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _buildStatusCard(context, state),
                const SizedBox(height: 16),
                _sectionTitle(localizations.webDavConnection),
                _buildConnectionCard(context, localizations, state),
                const SizedBox(height: 16),
                _sectionTitle(localizations.webDavAdvancedSection),
                _buildModeCard(context, localizations),
                const SizedBox(height: 12),
                _buildRetentionCard(context, localizations),
                const SizedBox(height: 12),
                _buildScopeCard(context, localizations),
                const SizedBox(height: 12),
                _buildActionsCard(context, localizations, state),
                const SizedBox(height: 24),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildStatusCard(BuildContext context, SyncViewState state) {
    final localizations = context.localizations();
    final scheme = Theme.of(context).colorScheme;
    final color = state.indicator == SyncIndicator.error
        ? scheme.error
        : state.indicator == SyncIndicator.syncing
            ? scheme.primary
            : state.indicator == SyncIndicator.pending
                ? scheme.tertiary
                : scheme.onSurfaceVariant;
    return Card(
      child: ListTile(
        leading: Icon(Icons.cloud_sync_rounded, color: color),
        title: Text(syncIndicatorLabel(localizations, state.indicator)),
        subtitle: state.localState.lastSyncAt == null
            ? Text(localizations.webDavNeverSynced)
            : Text(
                '${localizations.webDavLastSync} '
                '${state.localState.lastSyncAt!.toLocal().toString().substring(0, 16)}',
              ),
        trailing: FilledButton.tonal(
          onPressed: _busy || !state.isConfigured ? null : _syncNow,
          child: Text(localizations.webDavSyncNow),
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
  }

  Future<void> _exportWebDavQr() async {
    if (!_validateForm()) {
      return;
    }
    final payload = WebDavQrPayload(
      url: _urlController.text.trim(),
      username: _usernameController.text,
      password: _passwordController.text,
      syncPassword: _syncPasswordController.text,
    );
    await showWebDavQrDialog(context, payload);
  }

  Future<void> _importWebDavQr() async {
    if (_busy) {
      return;
    }
    final payload = await scanAndConfirmWebDavQr(context);
    if (payload == null || !mounted) {
      return;
    }
    _urlController.text = payload.url;
    _usernameController.text = payload.username;
    _passwordController.text = payload.password;
    _syncPasswordController.text = payload.syncPassword;
    setState(() {});
    await _save();
    if (mounted) {
      context.localizations().webDavQrImported.toast();
    }
  }

  Widget _buildConnectionCard(
    BuildContext context,
    AppLocalizations localizations,
    SyncViewState state,
  ) {
    final failure = _testFailure;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _urlController,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: localizations.webDavAddress,
                hintText: localizations.webDavAddressHint,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _usernameController,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: localizations.webDavUsername,
                hintText: localizations.webDavUsernameHint,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passwordController,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: localizations.webDavPassword,
                hintText: localizations.webDavPasswordHint,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _syncPasswordController,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: localizations.webDavSyncPassword,
                hintText: localizations.webDavSyncPasswordHint,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              localizations.webDavSyncPasswordWarning,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (failure != null) ...[
              const SizedBox(height: 8),
              Text(
                syncFailureMessage(localizations, failure.kind),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ] else if (_testSuccess) ...[
              const SizedBox(height: 8),
              Text(
                localizations.webDavTestSuccess,
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (canScanWebDavQr)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _importWebDavQr,
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                    label: Text(localizations.webDavQrImport),
                  ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _exportWebDavQr,
                  icon: const Icon(Icons.qr_code_2_rounded),
                  label: Text(localizations.webDavQrExport),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _test,
                  icon: const Icon(Icons.wifi_tethering_rounded),
                  label: Text(localizations.webDavTestConnection),
                ),
                FilledButton.icon(
                  onPressed: _busy ? null : _save,
                  icon: const Icon(Icons.save_rounded),
                  label: Text(localizations.webDavSave),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeCard(BuildContext context, AppLocalizations localizations) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              localizations.webDavMode,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            SegmentedButton<WebDavSyncMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: WebDavSyncMode.realtime,
                  label: Text(localizations.webDavModeRealtime),
                ),
                ButtonSegment(
                  value: WebDavSyncMode.dataSaver,
                  label: Text(localizations.webDavModeDataSaver),
                ),
                ButtonSegment(
                  value: WebDavSyncMode.manual,
                  label: Text(localizations.webDavModeManual),
                ),
              ],
              selected: <WebDavSyncMode>{_mode},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  setState(() => _mode = selection.first);
                  _persistOptions();
                }
              },
            ),
            const SizedBox(height: 8),
            Text(
              switch (_mode) {
                WebDavSyncMode.realtime => localizations.webDavModeRealtimeHint,
                WebDavSyncMode.dataSaver =>
                  localizations.webDavModeDataSaverHint,
                WebDavSyncMode.manual => localizations.webDavModeManualHint,
              },
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRetentionCard(
    BuildContext context,
    AppLocalizations localizations,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              localizations.webDavRetention,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            SegmentedButton<WebDavRetentionMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: WebDavRetentionMode.allPlatforms,
                  label: Text(localizations.webDavRetentionAll),
                ),
                ButtonSegment(
                  value: WebDavRetentionMode.perPlatform,
                  label: Text(localizations.webDavRetentionPerPlatform),
                ),
              ],
              selected: <WebDavRetentionMode>{_retentionMode},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  setState(() => _retentionMode = selection.first);
                }
              },
            ),
            const SizedBox(height: 8),
            Text(
              localizations.webDavRetentionHint,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (_retentionMode == WebDavRetentionMode.allPlatforms)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(localizations.webDavRetentionAll),
                trailing: _countStepper(
                  value: _retentionAll,
                  onChanged: (value) => setState(() => _retentionAll = value),
                ),
              )
            else
              for (final platform in SyncPlatform.values)
                if (platform != SyncPlatform.unknown)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(syncPlatformLabel(localizations, platform)),
                    trailing: _countStepper(
                      value: _platformCounts[platform] ?? _retentionAll,
                      onChanged: (value) => setState(
                        () => _platformCounts[platform] = value,
                      ),
                    ),
                  ),
          ],
        ),
      ),
    );
  }

  Widget _countStepper({
    required int value,
    required ValueChanged<int> onChanged,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          onPressed: value > SyncConfig.minRetention
              ? () => onChanged(value - 1)
              : null,
          icon: const Icon(Icons.remove_circle_outline_rounded),
        ),
        SizedBox(
          width: 36,
          child: Text('$value', textAlign: TextAlign.center),
        ),
        IconButton(
          onPressed: value < SyncConfig.maxRetention
              ? () => onChanged(value + 1)
              : null,
          icon: const Icon(Icons.add_circle_outline_rounded),
        ),
      ],
    );
  }

  Widget _buildScopeCard(
    BuildContext context,
    AppLocalizations localizations,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              localizations.webDavScope,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              localizations.webDavScopeHint,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            for (final category in SyncCategory.values)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(syncCategoryLabel(localizations, category)),
                value: _categories.contains(category),
                onChanged: (value) {
                  setState(() {
                    if (value) {
                      _categories.add(category);
                    } else {
                      _categories.remove(category);
                    }
                  });
                  _persistOptions();
                },
              ),
            const Divider(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(localizations.webDavRestoreLoginCookies),
              subtitle: Text(localizations.webDavRestoreLoginCookiesHint),
              value: _restoreLoginCookies,
              onChanged: (value) {
                setState(() => _restoreLoginCookies = value);
                _persistOptions();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionsCard(
    BuildContext context,
    AppLocalizations localizations,
    SyncViewState state,
  ) {
    final enabled = state.isConfigured && !_busy;
    return Card(
      clipBehavior: Clip.hardEdge,
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.sync_rounded),
            title: Text(localizations.webDavSyncNow),
            enabled: enabled,
            onTap: enabled ? _syncNow : null,
          ),
          ListTile(
            leading: const Icon(Icons.cloud_upload_rounded),
            title: Text(localizations.webDavForceUpload),
            enabled: enabled,
            onTap: enabled ? _forceUpload : null,
          ),
          ListTile(
            leading: const Icon(Icons.cloud_download_rounded),
            title: Text(localizations.webDavRestore),
            enabled: enabled,
            onTap: enabled ? _restoreRemote : null,
          ),
          ListTile(
            leading: const Icon(Icons.task_alt_rounded),
            title: Text(localizations.webDavTasks),
            onTap: () => context.push(RoutePath.syncTasks),
          ),
          ListTile(
            leading: const Icon(Icons.receipt_long_rounded),
            title: Text(localizations.webDavLogs),
            onTap: () => context.push(RoutePath.syncLogs),
          ),
        ],
      ),
    );
  }
}

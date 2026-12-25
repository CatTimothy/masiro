import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/bloc/global/sync_cubit.dart';
import 'package:masiro/data/sync/sync_local_store.dart';
import 'package:masiro/data/sync/sync_types.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/sync_l10n.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

class SyncLogsScreen extends StatefulWidget {
  const SyncLogsScreen({super.key});

  @override
  State<SyncLogsScreen> createState() => _SyncLogsScreenState();
}

class _SyncLogsScreenState extends State<SyncLogsScreen> {
  Future<List<SyncLogEntry>>? _future;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _future = context.read<SyncCubit>().loadLogs();
    }
  }

  void _reload() {
    setState(() {
      _future = context.read<SyncCubit>().loadLogs();
    });
  }

  Future<void> _clear() async {
    final localizations = context.localizations();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(localizations.syncLogClearConfirmTitle),
        content: Text(localizations.syncLogClearConfirm),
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
    await context.read<SyncCubit>().clearLogs();
    if (mounted) {
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Scaffold(
      appBar: AppBar(
        title: Text(localizations.syncLogTitle),
        actions: [
          IconButton(
            tooltip: localizations.refresh,
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: localizations.syncLogClear,
            onPressed: _clear,
            icon: const Icon(Icons.delete_sweep_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<List<SyncLogEntry>>(
          future: _future,
          builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: AppLoadingIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text(localizations.syncErrorUnknown));
          }
          final logs = snapshot.data ?? const <SyncLogEntry>[];
          if (logs.isEmpty) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _privacyNote(context),
                ),
                Expanded(
                  child: Center(child: Text(localizations.syncLogEmpty)),
                ),
              ],
            );
          }
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _privacyNote(context),
              for (final log in logs) _logCard(context, log),
            ],
          );
        },
        ),
      ),
    );
  }

  Widget _privacyNote(BuildContext context) {
    final localizations = context.localizations();
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 16,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              localizations.syncLogPrivacyNote,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  Widget _logCard(BuildContext context, SyncLogEntry log) {
    final localizations = context.localizations();
    final error = Theme.of(context).colorScheme.error;
    final color = log.success ? Theme.of(context).colorScheme.primary : error;
    final finishedStates = <String>{
      'completed',
      'noop',
      'uploaded',
      'downloaded',
      'applied',
      'tested',
      'configured',
      'recovered',
      'pruned',
      'latestUploaded',
    };
    final finished = log.success && finishedStates.contains(log.state);
    final IconData icon;
    if (!log.success) {
      icon = Icons.error_outline_rounded;
    } else if (finished) {
      icon = Icons.check_circle_outline_rounded;
    } else {
      icon = Icons.sync_rounded;
    }
    final tags = <String>[
      if (log.mode != null)
        '${localizations.webDavMode}: '
            '${syncModeLabel(localizations, log.mode)}',
      if (log.category != null)
        '${localizations.webDavScope}: '
            '${syncCategoryLabelByName(localizations, log.category)}',
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    syncLogStateLabel(localizations, log.state),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (finished || !log.success)
                  Text(
                    finished
                        ? localizations.syncLogSuccess
                        : localizations.syncLogFailed,
                    style: TextStyle(color: color),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${syncLogActionLabel(localizations, log.action)} · '
              '${syncTaskTriggerLabel(localizations, log.trigger)} · '
              '${syncLogDirectionLabel(localizations, log.direction)} · '
              '${log.time.toLocal().toString().substring(0, 16)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (tags.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(tags.join(' · ')),
            ],
            if (log.remoteCount != null) ...[
              const SizedBox(height: 4),
              Text(localizations.syncLogRemoteCount(log.remoteCount!)),
            ],
            if (log.itemCount != null) ...[
              const SizedBox(height: 4),
              Text(localizations.syncLogCount(log.itemCount!)),
            ],
            if (log.localVersion != null || log.remoteVersion != null) ...[
              const SizedBox(height: 4),
              Text(
                localizations.syncLogVersionPair(
                  '${log.localVersion ?? '-'}',
                  '${log.remoteVersion ?? '-'}',
                ),
              ),
            ],
            if (log.fileName != null) ...[
              const SizedBox(height: 4),
              Text('${localizations.syncLogFile}: ${log.fileName}'),
            ],
            if (log.version != null || log.platform != null) ...[
              const SizedBox(height: 4),
              Text(
                [
                  if (log.version != null)
                    '${localizations.syncLogVersion}: ${log.version}',
                  if (log.platform != null)
                    '${localizations.syncLogPlatform}: '
                        '${syncPlatformLabel(
                          localizations,
                          SyncPlatformInfo.fromWireName(log.platform),
                        )}',
                ].join(' · '),
              ),
            ],
            if (log.bytes != null) ...[
              const SizedBox(height: 4),
              Text('${localizations.syncLogBytes}: ${log.bytes}'),
            ],
            if (log.durationMs != null) ...[
              const SizedBox(height: 4),
              Text(
                '${localizations.syncLogDuration}: ${log.durationMs} ms',
              ),
            ],
            if (log.errorKind != null) ...[
              const SizedBox(height: 4),
              Text(
                '${localizations.syncLogError}: '
                '${syncFailureKindLabel(localizations, log.errorKind)}',
                style: TextStyle(color: error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

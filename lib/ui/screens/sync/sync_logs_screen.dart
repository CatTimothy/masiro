import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/bloc/global/sync_cubit.dart';
import 'package:masiro/data/sync/sync_local_store.dart';
import 'package:masiro/data/sync/sync_types.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/sync_l10n.dart';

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
      body: FutureBuilder<List<SyncLogEntry>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text(localizations.syncErrorUnknown));
          }
          final logs = snapshot.data ?? const <SyncLogEntry>[];
          if (logs.isEmpty) {
            return Center(child: Text(localizations.syncLogEmpty));
          }
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [for (final log in logs) _logCard(context, log)],
          );
        },
      ),
    );
  }

  Widget _logCard(BuildContext context, SyncLogEntry log) {
    final localizations = context.localizations();
    final error = Theme.of(context).colorScheme.error;
    final color = log.success ? Theme.of(context).colorScheme.primary : error;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  log.success
                      ? Icons.check_circle_outline_rounded
                      : Icons.error_outline_rounded,
                  color: color,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${syncLogActionLabel(localizations, log.action)} · '
                    '${syncTaskTriggerLabel(localizations, log.trigger)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text(
                  log.success
                      ? localizations.syncLogSuccess
                      : localizations.syncLogFailed,
                  style: TextStyle(color: color),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${syncLogDirectionLabel(localizations, log.direction)} · '
              '${log.time.toLocal().toString().substring(0, 16)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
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
                        '${syncPlatformLabel(localizations, SyncPlatformInfo.fromWireName(log.platform))}',
                ].join(' · '),
              ),
            ],
            if (log.durationMs != null) ...[
              const SizedBox(height: 4),
              Text(
                '${localizations.syncLogDuration}: ${log.durationMs} ms',
              ),
            ],
            if (log.error != null) ...[
              const SizedBox(height: 4),
              Text(
                '${localizations.syncLogError}: ${log.error}',
                style: TextStyle(color: error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/sync_cubit.dart';
import 'package:masiro/data/sync/sync_task.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/sync_l10n.dart';

class SyncTasksScreen extends StatelessWidget {
  const SyncTasksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Scaffold(
      appBar: AppBar(
        title: Text(localizations.syncTaskTitle),
        actions: [
          IconButton(
            tooltip: localizations.webDavLogs,
            onPressed: () => context.push(RoutePath.syncLogs),
            icon: const Icon(Icons.receipt_long_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: BlocBuilder<SyncCubit, SyncViewState>(
          builder: (context, state) {
          if (state.tasks.isEmpty) {
            return Center(
              child: Text(localizations.syncTaskEmpty),
            );
          }
          final running = state.tasks.where((task) => task.isRunning).toList();
          final history = state.tasks.where((task) => !task.isRunning).toList();
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (running.isNotEmpty) ...[
                _sectionTitle(context, localizations.syncTaskCurrent),
                for (final task in running) _taskCard(context, task),
                const SizedBox(height: 12),
              ],
              if (history.isNotEmpty) ...[
                _sectionTitle(context, localizations.syncTaskHistory),
                for (final task in history) _taskCard(context, task),
              ],
            ],
          );
        },
        ),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    );
  }

  Widget _taskCard(BuildContext context, SyncTask task) {
    final localizations = context.localizations();
    final color = switch (task.status) {
      SyncTaskStatus.failed => Theme.of(context).colorScheme.error,
      SyncTaskStatus.running => Theme.of(context).colorScheme.primary,
      _ => Theme.of(context).colorScheme.onSurfaceVariant,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  switch (task.action) {
                    SyncTaskAction.sync => Icons.sync_rounded,
                    SyncTaskAction.upload ||
                    SyncTaskAction.forceUpload =>
                      Icons.cloud_upload_rounded,
                    SyncTaskAction.download ||
                    SyncTaskAction.restore =>
                      Icons.cloud_download_rounded,
                  },
                  color: color,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    syncTaskActionLabel(localizations, task.action),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text(
                  syncTaskStatusLabel(localizations, task.status),
                  style: TextStyle(color: color),
                ),
              ],
            ),
            if (task.phase.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '${syncTaskPhaseLabel(localizations, task.phase)} · '
                '${syncTaskTriggerLabel(localizations, task.trigger)}',
              ),
            ],
            if (task.fileName != null) ...[
              const SizedBox(height: 4),
              Text(
                '${localizations.syncLogFile}: ${task.fileName}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (task.error != null) ...[
              const SizedBox(height: 4),
              Text(
                '${localizations.syncLogError}: '
                '${syncFailureKindLabel(localizations, task.error)}',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            if (task.isRunning) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(value: task.progress),
              if (!task.cancelable) ...[
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    localizations.syncCancelUnavailable,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
              if (task.cancelable) ...[
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => context.read<SyncCubit>().cancelCurrent(),
                    icon: const Icon(Icons.close_rounded),
                    label: Text(localizations.cancel),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

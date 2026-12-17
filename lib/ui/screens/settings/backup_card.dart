import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';

/// 设置页的「备份与恢复」入口。
class BackupCard extends StatelessWidget {
  const BackupCard({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Card(
      clipBehavior: Clip.hardEdge,
      child: ListTile(
        leading: const Icon(Icons.backup_rounded),
        title: Text(localizations.backupTitle),
        subtitle: Text(localizations.backupExportHint),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => context.push(RoutePath.backup),
      ),
    );
  }
}

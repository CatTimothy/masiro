import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/global/sync_cubit.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/backup.dart';
import 'package:masiro/misc/backup_file.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/toast.dart';

/// 导入备份弹窗：可以粘贴口令，也可以直接选备份文件。
///
/// 登录页和「备份与恢复」页共用。
Future<bool> showBackupImportDialog(BuildContext context) async {
  final localizations = context.localizations();
  final contentController = TextEditingController();
  final passwordController = TextEditingController();
  var error = '';

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) => AlertDialog(
        title: Text(localizations.backupImport),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: contentController,
                minLines: 3,
                maxLines: 6,
                decoration: InputDecoration(
                  hintText: localizations.backupContentHint,
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: localizations.backupPickFile,
                    onPressed: () async {
                      final content = await BackupFile.pick();
                      if (content != null && content.isNotEmpty) {
                        contentController.text = content;
                      }
                    },
                    icon: const Icon(Icons.folder_open_rounded),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: passwordController,
                obscureText: true,
                decoration: InputDecoration(
                  hintText: localizations.backupPasswordHint,
                  border: const OutlineInputBorder(),
                  errorText: error.isEmpty ? null : error,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(localizations.cancel),
          ),
          FilledButton(
            onPressed: () {
              if (contentController.text.trim().isEmpty) {
                setState(() => error = localizations.backupContentHint);
                return;
              }
              if (passwordController.text.trim().isEmpty) {
                setState(() => error = localizations.backupPasswordHint);
                return;
              }
              Navigator.of(dialogContext).pop(true);
            },
            child: Text(localizations.confirm),
          ),
        ],
      ),
    ),
  );

  final content = contentController.text.trim();
  final password = passwordController.text.trim();
  contentController.dispose();
  passwordController.dispose();
  if (confirmed != true) {
    return false;
  }

  final result = await BackupService.import(
    content: content,
    password: password,
  );
  if (!context.mounted) {
    return result.ok;
  }
  if (result.ok) {
    try {
      await getIt<UserRepository>().activateImportedAccount();
    } catch (error) {
      getIt<Logger>().e('activateImportedAccount failed', error: error);
    }
    localizations.backupImported(result.users).toast();
    // 恢复的 WebDAV 配置如果开启了自动同步，按导入的配置执行一次同步。
    if (context.mounted) {
      unawaited(context.read<SyncCubit>().afterManualBackupImported());
    }
  } else {
    (result.error ?? localizations.backupFailed).toast();
  }
  return result.ok;
}

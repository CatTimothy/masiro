import 'package:flutter/material.dart';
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
  const busy = false;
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
            onPressed:
                busy ? null : () => Navigator.of(dialogContext).pop(false),
            child: Text(localizations.cancel),
          ),
          FilledButton(
            onPressed: busy
                ? null
                : () {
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
            child: busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(localizations.confirm),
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
    localizations.backupImported(result.users).toast();
  } else {
    (result.error ?? localizations.backupFailed).toast();
  }
  return result.ok;
}

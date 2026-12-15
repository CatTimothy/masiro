import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:masiro/misc/backup.dart';
import 'package:masiro/misc/backup_file.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/share.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/ui/screens/settings/backup_import_dialog.dart';

/// 备份与恢复：导出/导入全部数据，或只分享当前账号（都用口令加密）。
class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  bool _includeFonts = true;
  var _busy = false;

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Scaffold(
      appBar: AppBar(title: Text(localizations.backupTitle)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            child: CheckboxListTile(
              value: _includeFonts,
              title: Text(
                Localizations.localeOf(context).languageCode == 'zh'
                    ? '备份包含字体（阅读字体 / 界面字体）'
                    : 'Include fonts in backup',
              ),
              subtitle: Text(
                Localizations.localeOf(context).languageCode == 'zh'
                    ? '关闭后备份里不含字体文件'
                    : 'Fonts are omitted when unchecked',
              ),
              onChanged: (v) => setState(() => _includeFonts = v ?? true),
            ),
          ),
          Card(
            clipBehavior: Clip.hardEdge,
            child: ListTile(
              leading: const Icon(Icons.upload_file_rounded),
              title: Text(localizations.backupExport),
              subtitle: Text(localizations.backupExportHint),
              onTap: _busy ? null : _export,
            ),
          ),
          Card(
            clipBehavior: Clip.hardEdge,
            child: ListTile(
              leading: const Icon(Icons.download_rounded),
              title: Text(localizations.backupImport),
              subtitle: Text(localizations.backupImportHint),
              onTap: _busy ? null : _import,
            ),
          ),
          Card(
            clipBehavior: Clip.hardEdge,
            child: ListTile(
              leading: const Icon(Icons.share_rounded),
              title: Text(localizations.backupShareAccount),
              subtitle: Text(localizations.backupShareAccountHint),
              onTap: _busy ? null : _shareAccount,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            localizations.backupNotice,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Future<String?> _askPassword() async {
    final localizations = context.localizations();
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(localizations.backupPassword),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          decoration: InputDecoration(
            hintText: localizations.backupPasswordHint,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(null),
            child: Text(localizations.cancel),
          ),
          FilledButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.length < 4) {
                return;
              }
              Navigator.of(dialogContext).pop(text);
            },
            child: Text(localizations.confirm),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _export() async {
    final localizations = context.localizations();
    final password = await _askPassword();
    if (password == null || !mounted) {
      return;
    }
    setState(() => _busy = true);
    try {
      final content = await BackupService.export(password: password);
      if (!mounted) {
        return;
      }
      await _showResult(localizations.backupExport, content);
    } catch (error) {
      if (mounted) {
        localizations.backupFailed.toast();
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _shareAccount() async {
    final localizations = context.localizations();
    final password = await _askPassword();
    if (password == null || !mounted) {
      return;
    }
    setState(() => _busy = true);
    try {
      final content = await BackupService.exportCurrentAccount(
        password: password,
      );
      if (!mounted) {
        return;
      }
      if (content == null) {
        localizations.backupNoAccount.toast();
        return;
      }
      final shared = await trySystemShare(content);
      if (!shared) {
        await Clipboard.setData(ClipboardData(text: content));
        if (mounted) {
          localizations.copied.toast();
        }
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _import() async {
    await showBackupImportDialog(context);
  }

  Future<void> _showResult(String title, String content) async {
    final localizations = context.localizations();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 480,
          child: SelectableText(
            content,
            style: const TextStyle(fontSize: 11),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: content));
              if (dialogContext.mounted) {
                Navigator.of(dialogContext).pop();
              }
              localizations.copied.toast();
            },
            child: Text(localizations.copyLogs),
          ),
          TextButton(
            onPressed: () async {
              final path = await BackupFile.save(
                content,
                includeFonts: _includeFonts,
              );
              if (dialogContext.mounted) {
                Navigator.of(dialogContext).pop();
              }
              if (path != null) {
                localizations.backupSaved.toast();
              }
            },
            child: Text(localizations.backupSaveFile),
          ),
          FilledButton(
            onPressed: () async {
              final shared = await trySystemShare(content);
              if (!shared) {
                await Clipboard.setData(ClipboardData(text: content));
              }
              if (dialogContext.mounted) {
                Navigator.of(dialogContext).pop();
              }
            },
            child: Text(localizations.shareLogs),
          ),
        ],
      ),
    );
  }
}

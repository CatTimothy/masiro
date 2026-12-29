import 'package:flutter/material.dart';
import 'package:masiro/data/network/update_checker.dart';
import 'package:masiro/misc/app_version.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/update_asset_resolver.dart';
import 'package:masiro/ui/widgets/update_download_dialog.dart';
import 'package:url_launcher/url_launcher.dart';

enum _UpdateAction { github, inApp }

/// 显示新版本选择；GitHub 下载仍走系统浏览器，软件内下载会下载并打开文件。
Future<void> showUpdateAvailableDialog(
  BuildContext context,
  AppUpdate update,
) async {
  final localizations = context.localizations();
  final asset = await UpdateAssetResolver.resolve(update);
  if (!context.mounted) {
    return;
  }
  final action = await showDialog<_UpdateAction>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(localizations.updateAvailable),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${localizations.newVersion}: ${update.version}'),
            Text('${localizations.currentVersion}: $appVersion'),
            const SizedBox(height: 12),
            if (asset != null) ...[
              Text(asset.name),
              if (asset.size != null)
                Text(
                  '${(asset.size! / 1024 / 1024).toStringAsFixed(1)} MB',
                  style: Theme.of(dialogContext).textTheme.bodySmall,
                ),
            ] else
              Text(localizations.updateNoMatchingAsset),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(localizations.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(_UpdateAction.github),
          child: Text(localizations.updateGithubDownload),
        ),
        FilledButton(
          onPressed: asset == null
              ? null
              : () => Navigator.of(dialogContext).pop(_UpdateAction.inApp),
          child: Text(localizations.updateInAppDownload),
        ),
      ],
    ),
  );
  if (!context.mounted || action == null) {
    return;
  }
  if (action == _UpdateAction.github) {
    final url = asset?.downloadUrl ?? update.releaseUrl;
    final opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && context.mounted) {
      localizations.operationFailed.toast();
    }
    return;
  }
  if (asset == null) {
    return;
  }
  await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => UpdateDownloadDialog(asset: asset),
  );
}

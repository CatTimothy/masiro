import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/network/update_checker.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/app_version.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/toast.dart';
import 'package:url_launcher/url_launcher.dart';

/// 检查更新 + 自动检查开关。
class UpdateCard extends StatefulWidget {
  const UpdateCard({super.key});

  @override
  State<UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends State<UpdateCard> {
  final _prefs = PreferencesRepository();
  bool _checking = false;

  Future<void> _check({bool silent = false}) async {
    final localizations = context.localizations();
    if (_checking) {
      return;
    }
    setState(() => _checking = true);
    try {
      final update = await UpdateChecker.check();
      if (!mounted) {
        return;
      }
      if (update == null) {
        if (!silent) {
          localizations.latestVersion.toast();
        }
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(localizations.updateAvailable),
          content: Text(
            '${localizations.newVersion}: ${update.version}\n'
            '${localizations.currentVersion}: ${appVersion}',
          ),
          actions: [
            TextButton(
              onPressed: () => context.pop(),
              child: Text(localizations.cancel),
            ),
            TextButton(
              onPressed: () => context.pop(true),
              child: Text(localizations.download),
            ),
          ],
        ),
      );
      if (confirmed == true) {
        await launchUrl(
          Uri.parse(update.downloadUrl),
          mode: LaunchMode.externalApplication,
        );
      }
    } on DioException catch (e) {
      if (!mounted) {
        return;
      }
      // 404 说明还没有发布 Release，不算失败。
      if (e.response?.statusCode == 404) {
        localizations.noReleaseYet.toast();
      } else {
        localizations.operationFailed.toast();
      }
    } catch (_) {
      if (!mounted) {
        return;
      }
      localizations.operationFailed.toast();
    } finally {
      if (mounted) {
        setState(() => _checking = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.system_update_alt_rounded),
            title: Text(localizations.checkUpdate),
            trailing: _checking
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.chevron_right_rounded),
            onTap: _checking ? null : () => _check(),
          ),
          SwitchListTile(
            title: Text(localizations.autoCheckUpdate),
            value: _prefs.autoCheckUpdate,
            onChanged: (value) async {
              await _prefs.setAutoCheckUpdate(value);
              if (mounted) {
                setState(() {});
              }
            },
          ),
        ],
      ),
    );
  }
}

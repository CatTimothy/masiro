import 'package:flutter/material.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/app_version.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/toast.dart';

/// 重置「更新内容弹窗」的本地状态。
class UpdatePopupCard extends StatefulWidget {
  const UpdatePopupCard({super.key});

  @override
  State<UpdatePopupCard> createState() => _UpdatePopupCardState();
}

class _UpdatePopupCardState extends State<UpdatePopupCard> {
  final _prefs = PreferencesRepository();

  Future<void> _reset() async {
    final localizations = context.localizations();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(localizations.settingsUpdatePopupResetConfirmTitle),
        content: Text(
          localizations.settingsUpdatePopupResetConfirmMessage,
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
    if (confirmed != true || !mounted) {
      return;
    }
    await _prefs.setUpdatePopupDontRemind(false);
    await _prefs.setUpdatePopupLastVersion(appVersion);
    if (!mounted) {
      return;
    }
    setState(() {});
    localizations.settingsUpdatePopupResetDone.toast();
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final dontRemind = _prefs.updatePopupDontRemind;
    return Card(
      child: ListTile(
        leading: const Icon(Icons.campaign_outlined),
        title: Text(localizations.settingsUpdatePopupTitle),
        subtitle: Text(
          dontRemind
              ? localizations.settingsUpdatePopupStatusOff
              : localizations.settingsUpdatePopupStatusOn,
        ),
        trailing: TextButton(
          onPressed: _reset,
          child: Text(localizations.settingsUpdatePopupResetAction),
        ),
      ),
    );
  }
}

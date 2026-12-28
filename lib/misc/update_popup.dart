import 'package:flutter/material.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/app_changelog.dart';
import 'package:masiro/misc/app_version.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/widgets/update_popup_dialog.dart';

/// Shows the one-time update notes for the current app version.
class UpdatePopupService {
  UpdatePopupService._();

  static Future<void> maybeShow() async {
    final prefs = PreferencesRepository();
    if (prefs.updatePopupDontRemind) {
      return;
    }
    if (prefs.updatePopupLastVersion == appVersion) {
      return;
    }

    var navigator = appRootNavigatorKey.currentState;
    for (var i = 0; i < 20 && navigator == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      navigator = appRootNavigatorKey.currentState;
    }
    if (navigator == null) {
      return;
    }
    final context = navigator.context;
    if (!context.mounted) {
      return;
    }

    final notes = changelogForVersion(
      appVersion,
      Localizations.localeOf(context),
    );
    // Mark it before showing: killing the app while the dialog is open must
    // not cause the same version to prompt again.
    await prefs.setUpdatePopupLastVersion(appVersion);
    if (!context.mounted) {
      return;
    }
    final dontRemind = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => UpdatePopupDialog(
        version: appVersion,
        notes: notes,
      ),
    );
    if (dontRemind ?? false) {
      await prefs.setUpdatePopupDontRemind(true);
    }
  }
}

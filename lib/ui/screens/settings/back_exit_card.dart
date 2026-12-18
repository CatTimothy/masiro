import 'package:flutter/material.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/context.dart';

/// 返回键行为：开启后需连续按两次才退出 App。
class BackExitCard extends StatefulWidget {
  const BackExitCard({super.key});

  @override
  State<BackExitCard> createState() => _BackExitCardState();
}

class _BackExitCardState extends State<BackExitCard> {
  final _prefs = PreferencesRepository();

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Card(
      child: SwitchListTile(
        secondary: const Icon(Icons.exit_to_app_rounded),
        title: Text(localizations.doubleBackToExit),
        subtitle: Text(localizations.doubleBackToExitDescription),
        value: _prefs.doubleBackToExit,
        onChanged: (value) async {
          await _prefs.setDoubleBackToExit(value);
          if (mounted) {
            setState(() {});
          }
        },
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/context.dart';

/// 自动签到开关：每天首次打开 App 时替所有已登录账号签到。
class AutoSignInCard extends StatefulWidget {
  const AutoSignInCard({super.key});

  @override
  State<AutoSignInCard> createState() => _AutoSignInCardState();
}

class _AutoSignInCardState extends State<AutoSignInCard> {
  final _prefs = PreferencesRepository();
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    _enabled = _prefs.autoSignIn;
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Card(
      child: SwitchListTile(
        secondary: const Icon(Icons.wb_twilight_rounded),
        title: Text(localizations.autoSignIn),
        subtitle: Text(localizations.autoSignInDescription),
        value: _enabled,
        onChanged: (value) async {
          setState(() => _enabled = value);
          await _prefs.setAutoSignIn(value);
        },
      ),
    );
  }
}

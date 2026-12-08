import 'package:flutter/material.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/context.dart';

/// 设置页里的「屏蔽 R17 作品」开关（默认打开，状态记忆）。
class HideR17Card extends StatefulWidget {
  const HideR17Card({super.key});

  @override
  State<HideR17Card> createState() => _HideR17CardState();
}

class _HideR17CardState extends State<HideR17Card> {
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    _enabled = PreferencesRepository().hideR17;
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Card(
      margin: EdgeInsets.zero,
      child: SwitchListTile(
        value: _enabled,
        secondary: const Icon(Icons.visibility_off_outlined),
        title: Text(localizations.settingsHideR17),
        subtitle: Text(localizations.settingsHideR17Hint),
        onChanged: (value) async {
          setState(() => _enabled = value);
          await PreferencesRepository().setHideR17(value);
        },
      ),
    );
  }
}

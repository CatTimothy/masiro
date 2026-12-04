import 'package:flutter/material.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/home_tab_notifier.dart';
import 'package:masiro/misc/toast.dart';

/// 首页刷新频率：不刷新 / 立刻刷新 / 5、10、30 分钟。
class HomeRefreshCard extends StatefulWidget {
  const HomeRefreshCard({super.key});

  @override
  State<HomeRefreshCard> createState() => _HomeRefreshCardState();
}

class _HomeRefreshCardState extends State<HomeRefreshCard> {
  int _minutes = PreferencesRepository.homeRefreshDefault;

  @override
  void initState() {
    super.initState();
    _minutes = PreferencesRepository().homeRefreshMinutes;
  }

  String _label(BuildContext context, int minutes) {
    final localizations = context.localizations();
    return switch (minutes) {
      -1 => localizations.never,
      0 => localizations.immediately,
      _ => localizations.everyMinutes(minutes),
    };
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Card(
      clipBehavior: Clip.hardEdge,
      child: ListTile(
        leading: const Icon(Icons.refresh_rounded),
        title: Text(localizations.homeRefreshInterval),
        subtitle: Text(_label(context, _minutes)),
        onTap: _pick,
      ),
    );
  }

  Future<void> _pick() async {
    final selected = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.localizations().homeRefreshInterval),
        children: [
          for (final minutes in PreferencesRepository.homeRefreshOptions)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(minutes),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Expanded(child: Text(_label(context, minutes))),
                    if (minutes == _minutes) const Icon(Icons.check),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (selected == null || !mounted) {
      return;
    }
    await PreferencesRepository().setHomeRefreshMinutes(selected);
    if (!mounted) {
      return;
    }
    setState(() => _minutes = selected);
    context.localizations().saved.toast();
  }

}

/// 「切回首页时是否停留在上次的子页面」开关。
class RememberHomeTabCard extends StatefulWidget {
  const RememberHomeTabCard({super.key});

  @override
  State<RememberHomeTabCard> createState() => _RememberHomeTabCardState();
}

class _RememberHomeTabCardState extends State<RememberHomeTabCard> {
  bool _value = true;

  @override
  void initState() {
    super.initState();
    _value = PreferencesRepository().rememberHomeTab;
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Card(
      clipBehavior: Clip.hardEdge,
      child: SwitchListTile(
        secondary: const Icon(Icons.tab_rounded),
        title: Text(localizations.rememberHomeTab),
        subtitle: Text(localizations.rememberHomeTabHint),
        value: _value,
        onChanged: (value) async {
          await PreferencesRepository().setRememberHomeTab(value);
          if (!mounted) {
            return;
          }
          setState(() => _value = value);
        },
      ),
    );
  }
}

/// 冷启动时是否恢复到上次停留的分页（默认关闭）。
class RestoreHomeTabCard extends StatefulWidget {
  const RestoreHomeTabCard({super.key});

  @override
  State<RestoreHomeTabCard> createState() => _RestoreHomeTabCardState();
}

class _RestoreHomeTabCardState extends State<RestoreHomeTabCard> {
  bool _value = false;

  @override
  void initState() {
    super.initState();
    _value = PreferencesRepository().restoreHomeTabOnLaunch;
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Card(
      clipBehavior: Clip.hardEdge,
      child: SwitchListTile(
        secondary: const Icon(Icons.restore_rounded),
        title: Text(localizations.restoreHomeTabOnLaunch),
        subtitle: Text(localizations.restoreHomeTabOnLaunchHint),
        value: _value,
        onChanged: (value) async {
          final prefs = PreferencesRepository();
          await prefs.setRestoreHomeTabOnLaunch(value);
          if (value) {
            // 开启时以"当前分页"为基线，避免读取开关打开前的旧记录。
            await prefs.setHomeTabIndex(currentHomeTabIndex);
          }
          if (!mounted) {
            return;
          }
          setState(() => _value = value);
        },
      ),
    );
  }
}

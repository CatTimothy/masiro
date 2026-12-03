import 'package:flutter/material.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/context.dart';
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

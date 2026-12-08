import 'package:flutter/material.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/context.dart';

/// 设置页里的阅读设置：和阅读页内的设置面板共用同一份偏好。
class ReaderSettingsCard extends StatefulWidget {
  const ReaderSettingsCard({super.key});

  @override
  State<ReaderSettingsCard> createState() => _ReaderSettingsCardState();
}

class _ReaderSettingsCardState extends State<ReaderSettingsCard> {
  late bool _firstLineIndent;
  late bool _showOriginalBlank;
  late bool _showChapterActions;
  late bool _allowTextSelection;

  @override
  void initState() {
    super.initState();
    final prefs = PreferencesRepository();
    _firstLineIndent = prefs.firstLineIndent;
    _showOriginalBlank = prefs.showOriginalBlank;
    _showChapterActions = prefs.showChapterActions;
    _allowTextSelection = prefs.allowTextSelection;
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.chrome_reader_mode_outlined),
            title: Text(localizations.readerSettings),
            subtitle: Text(localizations.readerFirstLineIndentHint),
          ),
          SwitchListTile(
            value: _firstLineIndent,
            title: Text(localizations.readerFirstLineIndent),
            subtitle: Text(localizations.readerFirstLineIndentHint),
            onChanged: (value) async {
              setState(() => _firstLineIndent = value);
              await PreferencesRepository().setFirstLineIndent(value);
            },
          ),
          SwitchListTile(
            value: _showOriginalBlank,
            title: Text(localizations.readerShowOriginalBlank),
            subtitle: Text(localizations.readerShowOriginalBlankHint),
            onChanged: (value) async {
              setState(() => _showOriginalBlank = value);
              await PreferencesRepository().setShowOriginalBlank(value);
            },
          ),
          SwitchListTile(
            value: _showChapterActions,
            title: Text(localizations.readerShowChapterActions),
            subtitle: Text(localizations.readerShowChapterActionsHint),
            onChanged: (value) async {
              setState(() => _showChapterActions = value);
              await PreferencesRepository().setShowChapterActions(value);
            },
          ),
          SwitchListTile(
            value: _allowTextSelection,
            title: Text(localizations.readerAllowTextSelection),
            subtitle: Text(localizations.readerAllowTextSelectionHint),
            onChanged: (value) async {
              setState(() => _allowTextSelection = value);
              await PreferencesRepository().setAllowTextSelection(value);
            },
          ),
        ],
      ),
    );
  }
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/debug_tools.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/reader_font.dart';
import 'package:masiro/misc/reader_paper.dart';
import 'package:masiro/ui/screens/settings/online_reading_settings.dart';
import 'package:masiro/ui/screens/settings/reader_paper_settings.dart';
import 'package:masiro/ui/widgets/settings_section.dart';

class SettingsSheet extends StatefulWidget {
  final int fontSize;
  final ReaderSettings settings;
  final ReaderPaper paper;
  final void Function(ReaderPaper paper) onPaperChanged;

  final void Function(int fontSize) onFontSizeChanged;
  final void Function(ReaderDirection direction, bool perNovel)
      onDirectionChanged;
  final void Function(bool autoNextChapter) onAutoNextChapterChanged;
  final void Function(double horizontal, double vertical) onMarginsChanged;
  final void Function(bool enabled) onVolumeKeysChanged;
  final void Function(bool enabled) onShowOriginalBlankChanged;
  final void Function(bool enabled) onFirstLineIndentChanged;
  final void Function(bool enabled) onShowChapterActionsChanged;
  final void Function(bool enabled) onAllowTextSelectionChanged;
  final void Function(ReaderPageTurn pageTurn) onPageTurnChanged;

  const SettingsSheet({
    super.key,
    required this.fontSize,
    required this.settings,
    required this.paper,
    required this.onPaperChanged,
    required this.onFontSizeChanged,
    required this.onDirectionChanged,
    required this.onAutoNextChapterChanged,
    required this.onMarginsChanged,
    required this.onVolumeKeysChanged,
    required this.onShowOriginalBlankChanged,
    required this.onFirstLineIndentChanged,
    required this.onShowChapterActionsChanged,
    required this.onAllowTextSelectionChanged,
    required this.onPageTurnChanged,
  });

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  late int fontSize;
  late ReaderSettings settings;
  late ReaderPaper paper;
  final _prefs = PreferencesRepository();
  String _fontFamily = 'system';

  @override
  void initState() {
    super.initState();
    fontSize = widget.fontSize;
    settings = widget.settings;
    paper = widget.paper;
    _fontFamily = _prefs.readerFontFamily;
  }

  Future<void> _removeFont() async {
    final path = _prefs.readerFontFilePath;
    if (path != null) {
      try {
        await File(path).delete();
      } catch (_) {
        // 文件已不在就算了
      }
    }
    await _prefs.setReaderFontFilePath(null);
    if (!mounted) {
      return;
    }
    setState(() => _fontFamily = 'system');
    await _prefs.setReaderFontFamily('system');
    readerFontFamilyNotifier.value = 'system';
  }

  Future<void> _importFont() async {
    try {
      final picked = await pickFontFile();
      if (picked == null) {
        return;
      }
      final path = await importReaderFontFile(picked.bytes, picked.name);
      if (path == null) {
        return;
      }
      await _prefs.setReaderFontFilePath(path);
      await loadCustomReaderFont(_prefs);
      if (!mounted) {
        return;
      }
      setState(() => _fontFamily = 'custom');
      await _prefs.setReaderFontFamily('custom');
      readerFontFamilyNotifier.value = 'custom';
    } catch (_) {
      // 忽略
    }
  }

  String _pageTurnLabel(BuildContext context, ReaderPageTurn pageTurn) {
    final localizations = context.localizations();
    return switch (pageTurn) {
      ReaderPageTurn.none => localizations.readerPageTurnNone,
      ReaderPageTurn.cover => localizations.readerPageTurnCover,
      ReaderPageTurn.coverFade => localizations.readerPageTurnCoverFade,
      ReaderPageTurn.curl => localizations.readerPageTurnCurl,
      ReaderPageTurn.peel => localizations.readerPageTurnPeel,
      ReaderPageTurn.translate => localizations.readerPageTurnTranslate,
    };
  }

  String _directionLabel(BuildContext context, ReaderDirection direction) {
    final localizations = context.localizations();
    return switch (direction) {
      ReaderDirection.vertical => localizations.readerDirectionVertical,
      ReaderDirection.horizontalLtr => localizations.readerDirectionLtr,
      ReaderDirection.horizontalRtl => localizations.readerDirectionRtl,
    };
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final reduceMotion = reduceMotionOf(context);

    final localView = SingleChildScrollView(
      padding: const EdgeInsets.only(left: 20, right: 20, bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SettingsSection(
            id: 'reader-sheet-font-size',
            title: localizations.fontSize,
            showDivider: false,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Slider(
                      value: fontSize.toDouble(),
                      min: readerMinFontSize.toDouble(),
                      max: readerMaxFontSize.toDouble(),
                      divisions: readerMaxFontSize - readerMinFontSize,
                      label: fontSize.toString(),
                      onChanged: (value) {
                        setState(() => fontSize = value.toInt());
                        widget.onFontSizeChanged(value.toInt());
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
          SettingsSection(
            id: 'reader-sheet-font',
            title: '字体',
            children: [
              ...const {
                'system': '系统默认',
                'custom': '导入的字体',
              }.entries.map(
                    (entry) => RadioListTile<String>(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: entry.key,
                      // ignore: deprecated_member_use
                      groupValue: _fontFamily,
                      title: Text(entry.value),
                      // ignore: deprecated_member_use
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        setState(() => _fontFamily = value);
                        _prefs.setReaderFontFamily(value);
                        readerFontFamilyNotifier.value = value;
                      },
                    ),
                  ),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.file_open_outlined),
                title: const Text('导入字体文件（.ttf / .otf）'),
                onTap: _importFont,
              ),
              if (_prefs.readerFontFilePath != null)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('删除已导入的字体'),
                  onTap: _removeFont,
                ),
            ],
          ),
          SettingsSection(
            id: 'reader-sheet-direction',
            title: localizations.readerDirection,
            children: [
              ...ReaderDirection.values.map(
                (direction) => RadioListTile<ReaderDirection>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: direction,
                  // ignore: deprecated_member_use
                  groupValue: settings.direction,
                  title: Text(_directionLabel(context, direction)),
                  // ignore: deprecated_member_use
                  onChanged: (value) {
                    if (value == null) {
                      return;
                    }
                    setState(() {
                      settings = settings.copyWith(direction: value);
                    });
                    widget.onDirectionChanged(value, settings.perNovel);
                  },
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: settings.perNovel,
                title: Text(localizations.readerDirectionPerNovel),
                subtitle: Text(localizations.readerDirectionPerNovelHint),
                onChanged: (value) {
                  setState(() {
                    settings = settings.copyWith(perNovel: value);
                  });
                  widget.onDirectionChanged(settings.direction, value);
                },
              ),
            ],
          ),
          if (settings.direction.isHorizontal)
            SettingsSection(
              id: 'reader-sheet-page-turn',
              title: localizations.readerPageTurn,
              children: [
                if (reduceMotion)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      localizations.readerPageTurnReduceMotionHint,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ...ReaderPageTurn.values.map(
                  (pageTurn) => RadioListTile<ReaderPageTurn>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: pageTurn,
                    // ignore: deprecated_member_use
                    groupValue: settings.pageTurn,
                    title: Text(_pageTurnLabel(context, pageTurn)),
                    // ignore: deprecated_member_use
                    onChanged: reduceMotion
                        ? null
                        : (value) {
                            if (value == null) {
                              return;
                            }
                            setState(() {
                              settings = settings.copyWith(pageTurn: value);
                            });
                            if (showDebugTools &&
                                getIt.isRegistered<Logger>()) {
                              getIt<Logger>().i('page-turn: tap ${value.name}');
                            }
                            readerPageTurnNotifier.value = value;
                            widget.onPageTurnChanged(value);
                          },
                  ),
                ),
              ],
            ),
          SettingsSection(
            id: 'reader-sheet-paper',
            title: localizations.readerPaper,
            children: [
              ReaderPaperSettings(
                paper: paper,
                onChanged: (next) {
                  setState(() => paper = next);
                  widget.onPaperChanged(next);
                },
              ),
            ],
          ),
          SettingsSection(
            id: 'reader-sheet-spacing',
            title: localizations.readerSpacing,
            children: [
              Row(
                children: [
                  Text(localizations.readerMarginHorizontal),
                  Expanded(
                    child: Slider(
                      value: settings.horizontalMargin,
                      min: 0,
                      max: 80,
                      divisions: 16,
                      label: settings.horizontalMargin.round().toString(),
                      onChanged: (value) {
                        setState(() {
                          settings = settings.copyWith(horizontalMargin: value);
                        });
                        widget.onMarginsChanged(
                          value,
                          settings.verticalMargin,
                        );
                      },
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Text(localizations.readerMarginVertical),
                  Expanded(
                    child: Slider(
                      value: settings.verticalMargin,
                      min: 0,
                      max: 80,
                      divisions: 16,
                      label: settings.verticalMargin.round().toString(),
                      onChanged: (value) {
                        setState(() {
                          settings = settings.copyWith(verticalMargin: value);
                        });
                        widget.onMarginsChanged(
                          settings.horizontalMargin,
                          value,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
          SettingsSection(
            id: 'reader-sheet-other',
            title: localizations.readerOther,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: settings.autoNextChapter,
                title: Text(localizations.autoNextChapter),
                subtitle: Text(localizations.autoNextChapterHint),
                onChanged: (value) {
                  setState(() {
                    settings = settings.copyWith(autoNextChapter: value);
                  });
                  widget.onAutoNextChapterChanged(value);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: settings.showChapterActions,
                title: Text(localizations.readerShowChapterActions),
                subtitle: Text(localizations.readerShowChapterActionsHint),
                onChanged: (value) {
                  setState(() {
                    settings = settings.copyWith(showChapterActions: value);
                  });
                  widget.onShowChapterActionsChanged(value);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: settings.allowTextSelection,
                title: Text(localizations.readerAllowTextSelection),
                subtitle: Text(localizations.readerAllowTextSelectionHint),
                onChanged: (value) {
                  setState(() {
                    settings = settings.copyWith(allowTextSelection: value);
                  });
                  widget.onAllowTextSelectionChanged(value);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: settings.firstLineIndent,
                title: Text(localizations.readerFirstLineIndent),
                subtitle: Text(localizations.readerFirstLineIndentHint),
                onChanged: (value) {
                  setState(() {
                    settings = settings.copyWith(firstLineIndent: value);
                  });
                  widget.onFirstLineIndentChanged(value);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: settings.showOriginalBlank,
                title: Text(localizations.readerShowOriginalBlank),
                subtitle: Text(localizations.readerShowOriginalBlankHint),
                onChanged: (value) {
                  setState(() {
                    settings = settings.copyWith(showOriginalBlank: value);
                  });
                  widget.onShowOriginalBlankChanged(value);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: settings.volumeKeysPageTurn,
                title: Text(localizations.volumeKeysPageTurn),
                subtitle: Text(localizations.volumeKeysPageTurnHint),
                onChanged: (value) {
                  setState(() {
                    settings = settings.copyWith(volumeKeysPageTurn: value);
                  });
                  widget.onVolumeKeysChanged(value);
                },
              ),
            ],
          ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : MediaQuery.sizeOf(context).height * 9 / 16;
        return DefaultTabController(
          length: 2,
          child: SizedBox(
            height: height,
            child: Column(
              children: [
                TabBar(
                  tabs: [
                    Tab(text: localizations.readerSettingsLocal),
                    Tab(text: localizations.readerSettingsOnline),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      localView,
                      const OnlineReadingSettingsView(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

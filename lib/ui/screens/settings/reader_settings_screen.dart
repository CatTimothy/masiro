import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/app_configuration_repository.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/reader_font.dart';
import 'package:masiro/misc/reader_paper.dart';
import 'package:masiro/ui/screens/settings/online_reading_settings.dart';
import 'package:masiro/ui/screens/settings/reader_paper_settings.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
import 'package:masiro/ui/widgets/settings_section.dart';

/// 阅读设置页（更多 → 设置 → 阅读设置）。
///
/// 除了「仅对本作品生效」之外，阅读页设置面板里的选项都在这里；
/// 两边共用同一份偏好。
class ReaderSettingsScreen extends StatefulWidget {
  const ReaderSettingsScreen({super.key});

  @override
  State<ReaderSettingsScreen> createState() => _ReaderSettingsScreenState();
}

class _ReaderSettingsScreenState extends State<ReaderSettingsScreen> {
  final PreferencesRepository _prefs = PreferencesRepository();

  int _fontSize = defaultFontSize;
  String _fontFamily = 'system';
  bool _fontSizeLoaded = false;
  ReaderDirection _direction = ReaderDirection.vertical;
  ReaderPageTurn _pageTurn = ReaderPageTurn.none;
  bool _autoNextChapter = true;
  double _marginH = 20;
  double _marginV = 12;
  bool _volumeKeys = true;
  bool _showChapterActions = true;
  bool _allowTextSelection = false;
  bool _firstLineIndent = true;
  bool _showOriginalBlank = false;
  ReaderPaper _paper = ReaderPaper.load();

  @override
  void initState() {
    super.initState();
    _fontFamily = _prefs.readerFontFamily;
    _direction = ReaderDirection.values.firstWhere(
      (value) => value.name == _prefs.readerDirection,
      orElse: () => ReaderDirection.vertical,
    );
    _autoNextChapter = _prefs.autoNextChapter;
    _marginH = _prefs.readerMarginH;
    _marginV = _prefs.readerMarginV;
    _volumeKeys = _prefs.volumeKeysPageTurn;
    _showChapterActions = _prefs.showChapterActions;
    _allowTextSelection = _prefs.allowTextSelection;
    _firstLineIndent = _prefs.firstLineIndent;
    _showOriginalBlank = _prefs.showOriginalBlank;
    _pageTurn = ReaderPageTurn.fromName(_prefs.readerPageTurn);
    _loadFontSize();
  }

  Future<void> _loadFontSize() async {
    final config =
        await getIt<AppConfigurationRepository>().getAppConfiguration();
    if (mounted) {
      setState(() {
        _fontSize = config.fontSize;
        _fontSizeLoaded = true;
      });
    }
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
      // 选择/读取失败就什么都不做
    }
  }

  Future<void> _saveFontSize(int value) async {
    final repository = getIt<AppConfigurationRepository>();
    final config = await repository.getAppConfiguration();
    await repository.putAppConfiguration(config.copyWith(fontSize: value));
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final reduceMotion = reduceMotionOf(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: () => context.pop(),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: Text(localizations.readerSettings),
        ),
        body: SafeArea(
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
                    ListView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                      children: [
            SettingsSection(
              id: 'reader-screen-font-size',
              title: localizations.fontSize,
              showDivider: false,
              children: [
                Row(
                  children: [
                    Expanded(
                      // 字号存在数据库里，读完再显示滑块，避免先跳到最小值再回弹
                      child: !_fontSizeLoaded
                          ? const SizedBox(
                              height: 48,
                              child: Center(
                                child: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: AppLoadingIndicator(strokeWidth: 2),
                                ),
                              ),
                            )
                          : Slider(
                        value: _fontSize.toDouble(),
                        min: readerMinFontSize.toDouble(),
                        max: readerMaxFontSize.toDouble(),
                        divisions: readerMaxFontSize - readerMinFontSize,
                        label: _fontSize.toString(),
                        onChanged: (value) {
                          setState(() => _fontSize = value.toInt());
                          _saveFontSize(value.toInt());
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
            SettingsSection(
              id: 'reader-screen-font',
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
              id: 'reader-screen-direction',
              title: localizations.readerDirection,
              children: [
                ...ReaderDirection.values.map(
                  (direction) => RadioListTile<ReaderDirection>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: direction,
                    // ignore: deprecated_member_use
                    groupValue: _direction,
                    title: Text(_directionLabel(context, direction)),
                    // ignore: deprecated_member_use
                    onChanged: (value) {
                      if (value == null) {
                        return;
                      }
                      setState(() => _direction = value);
                      _prefs.setReaderDirection(value.name);
                    },
                  ),
                ),
              ],
            ),
            if (_direction.isHorizontal)
              SettingsSection(
                id: 'reader-screen-page-turn',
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
                      groupValue: _pageTurn,
                      title: Text(_pageTurnLabel(context, pageTurn)),
                      // ignore: deprecated_member_use
                      onChanged: reduceMotion
                          ? null
                          : (value) {
                              if (value == null) {
                                return;
                              }
                              setState(() => _pageTurn = value);
                              readerPageTurnNotifier.value = value;
                              _prefs.setReaderPageTurn(value.name);
                            },
                    ),
                  ),
                ],
              ),
            SettingsSection(
              id: 'reader-screen-paper',
              title: localizations.readerPaper,
              children: [
                ReaderPaperSettings(
                  paper: _paper,
                  onChanged: (next) {
                    setState(() => _paper = next);
                    next.save();
                  },
                ),
              ],
            ),
            SettingsSection(
              id: 'reader-screen-spacing',
              title: localizations.readerSpacing,
              children: [
                Row(
                  children: [
                    Text(localizations.readerMarginHorizontal),
                    Expanded(
                      child: Slider(
                        value: _marginH,
                        min: 0,
                        max: 80,
                        divisions: 16,
                        label: _marginH.round().toString(),
                        onChanged: (value) {
                          setState(() => _marginH = value);
                          _prefs.setReaderMarginH(value);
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
                        value: _marginV,
                        min: 0,
                        max: 80,
                        divisions: 16,
                        label: _marginV.round().toString(),
                        onChanged: (value) {
                          setState(() => _marginV = value);
                          _prefs.setReaderMarginV(value);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
            SettingsSection(
              id: 'reader-screen-other',
              title: localizations.readerOther,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _autoNextChapter,
                  title: Text(localizations.autoNextChapter),
                  subtitle: Text(localizations.autoNextChapterHint),
                  onChanged: (value) {
                    setState(() => _autoNextChapter = value);
                    _prefs.setAutoNextChapter(value);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _volumeKeys,
                  title: Text(localizations.volumeKeysPageTurn),
                  subtitle: Text(localizations.volumeKeysPageTurnHint),
                  onChanged: (value) {
                    setState(() => _volumeKeys = value);
                    _prefs.setVolumeKeysPageTurn(value);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _showChapterActions,
                  title: Text(localizations.readerShowChapterActions),
                  subtitle: Text(localizations.readerShowChapterActionsHint),
                  onChanged: (value) {
                    setState(() => _showChapterActions = value);
                    _prefs.setShowChapterActions(value);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _allowTextSelection,
                  title: Text(localizations.readerAllowTextSelection),
                  subtitle: Text(localizations.readerAllowTextSelectionHint),
                  onChanged: (value) {
                    setState(() => _allowTextSelection = value);
                    _prefs.setAllowTextSelection(value);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _firstLineIndent,
                  title: Text(localizations.readerFirstLineIndent),
                  subtitle: Text(localizations.readerFirstLineIndentHint),
                  onChanged: (value) {
                    setState(() => _firstLineIndent = value);
                    _prefs.setFirstLineIndent(value);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _showOriginalBlank,
                  title: Text(localizations.readerShowOriginalBlank),
                  subtitle: Text(localizations.readerShowOriginalBlankHint),
                  onChanged: (value) {
                    setState(() => _showOriginalBlank = value);
                    _prefs.setShowOriginalBlank(value);
                  },
                ),
              ],
            ),
          ],
                    ),
                    const OnlineReadingSettingsView(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
}

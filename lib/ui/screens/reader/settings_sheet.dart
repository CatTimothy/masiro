import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/misc/color_compat.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/reader_paper.dart';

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
  });

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  late int fontSize;
  late ReaderSettings settings;
  late ReaderPaper paper;

  @override
  void initState() {
    super.initState();
    fontSize = widget.fontSize;
    settings = widget.settings;
    paper = widget.paper;
  }

  static const paperColors = <Color>[
    Color(0xFFF3DDB3),
    Color(0xFFF7F3E8),
    Color(0xFFE8F1E4),
    Color(0xFFEDEDED),
    Color(0xFF2B2B2B),
    Color(0xFF121212),
  ];

  static const textColors = <Color>[
    Color(0xFF1F1F1F),
    Color(0xFF5B4636),
    Color(0xFFF5EBDC),
    Color(0xFFFFFFFF),
  ];

  String _paperModeLabel(BuildContext context, ReaderPaperMode mode) {
    final localizations = context.localizations();
    return switch (mode) {
      ReaderPaperMode.theme => localizations.readerPaperTheme,
      ReaderPaperMode.color => localizations.readerPaperColor,
      ReaderPaperMode.builtin => localizations.readerPaperBuiltin,
      ReaderPaperMode.image => localizations.readerPaperImage,
    };
  }

  String _fitLabel(BuildContext context, ReaderPaperFit fit) {
    final localizations = context.localizations();
    return switch (fit) {
      ReaderPaperFit.crop => localizations.readerPaperFitCrop,
      ReaderPaperFit.contain => localizations.readerPaperFitContain,
      ReaderPaperFit.stretch => localizations.readerPaperFitStretch,
    };
  }

  String _builtinLabel(BuildContext context, String id) {
    final localizations = context.localizations();
    return switch (id) {
      'vine_yellow' => localizations.readerPaperVineYellow,
      _ => id,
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

    return SingleChildScrollView(
      padding: const EdgeInsets.only(left: 20, right: 20, bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: [
              Text(localizations.fontSize),
              Expanded(
                child: Slider(
                  value: fontSize.toDouble(),
                  min: 12,
                  max: 32,
                  divisions: 20,
                  label: fontSize.toString(),
                  onChanged: (value) {
                    setState(() => fontSize = value.toInt());
                    widget.onFontSizeChanged(value.toInt());
                  },
                ),
              ),
            ],
          ),
          const Divider(),
          Text(
            localizations.readerDirection,
            style: Theme.of(context).textTheme.titleSmall,
          ),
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
          const Divider(),
          Text(
            localizations.readerPaper,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            children: [
              for (final mode in ReaderPaperMode.values)
                ChoiceChip(
                  label: Text(_paperModeLabel(context, mode)),
                  selected: paper.mode == mode,
                  onSelected: (selected) {
                    if (!selected) {
                      return;
                    }
                    setState(() => paper = paper.copyWith(mode: mode));
                    widget.onPaperChanged(paper);
                  },
                ),
            ],
          ),
          if (paper.mode == ReaderPaperMode.color)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 10,
                runSpacing: 6,
                children: [
                  for (final color in paperColors)
                    _ColorDot(
                      color: color,
                      selected: colorToArgb32(paper.color) == colorToArgb32(color),
                      onTap: () {
                        setState(() => paper = paper.copyWith(color: color));
                        widget.onPaperChanged(paper);
                      },
                    ),
                ],
              ),
            ),
          if (paper.mode == ReaderPaperMode.image) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      final path = await pickPaperImage();
                      if (path == null) {
                        return;
                      }
                      setState(
                        () => paper = paper.copyWith(
                          mode: ReaderPaperMode.image,
                          imagePath: path,
                        ),
                      );
                      widget.onPaperChanged(paper);
                    },
                    icon: const Icon(Icons.image_rounded),
                    label: Text(localizations.readerPaperPickImage),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final fit in ReaderPaperFit.values)
                    ChoiceChip(
                      label: Text(_fitLabel(context, fit)),
                      selected: paper.fit == fit,
                      onSelected: (selected) {
                        if (!selected) {
                          return;
                        }
                        setState(() => paper = paper.copyWith(fit: fit));
                        widget.onPaperChanged(paper);
                      },
                    ),
                ],
              ),
            ),
          ],
          if (paper.mode == ReaderPaperMode.builtin) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final builtin in builtinPapers)
                    ChoiceChip(
                      label: Text(_builtinLabel(context, builtin.id)),
                      selected: paper.builtin == builtin.id,
                      onSelected: (selected) {
                        if (!selected) {
                          return;
                        }
                        setState(
                          () => paper = paper.copyWith(builtin: builtin.id),
                        );
                        widget.onPaperChanged(paper);
                      },
                    ),
                ],
              ),
            ),
          ],
          if (paper.mode != ReaderPaperMode.theme)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: paper.dark,
              title: Text(localizations.readerPaperDark),
              onChanged: (value) {
                setState(() => paper = paper.copyWith(dark: value));
                widget.onPaperChanged(paper);
              },
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: paper.autoTextColor,
            title: Text(localizations.readerTextColorAuto),
            onChanged: (value) {
              setState(() => paper = paper.copyWith(autoTextColor: value));
              widget.onPaperChanged(paper);
            },
          ),
          if (!paper.autoTextColor)
            Wrap(
              spacing: 10,
              runSpacing: 6,
              children: [
                for (final color in textColors)
                  _ColorDot(
                    color: color,
                    selected: colorToArgb32(paper.textColor) == colorToArgb32(color),
                    onTap: () {
                      setState(() => paper = paper.copyWith(textColor: color));
                      widget.onPaperChanged(paper);
                    },
                  ),
              ],
            ),
          const Divider(),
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
          const Divider(),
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
                      settings =
                          settings.copyWith(horizontalMargin: value);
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
    );
  }
}

/// 颜色选择圆点。
class _ColorDot extends StatelessWidget {
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _ColorDot({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).dividerColor,
            width: selected ? 2.5 : 1,
          ),
        ),
      ),
    );
  }
}

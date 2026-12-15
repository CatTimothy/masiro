import 'dart:async';

import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:flutter/material.dart';
import 'package:masiro/misc/color_compat.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/reader_paper.dart';

/// 纸张设置（阅读页设置面板与「更多 → 阅读设置」共用，读写同一份配置）。
class ReaderPaperSettings extends StatefulWidget {
  final ReaderPaper paper;
  final ValueChanged<ReaderPaper> onChanged;

  const ReaderPaperSettings({
    super.key,
    required this.paper,
    required this.onChanged,
  });

  @override
  State<ReaderPaperSettings> createState() => _ReaderPaperSettingsState();
}

class _ReaderPaperSettingsState extends State<ReaderPaperSettings> {
  static const _paperColors = <Color>[
    Color(0xFFF3DDB3),
    Color(0xFFF7F3E8),
    Color(0xFFE8F1E4),
    Color(0xFFEDEDED),
    Color(0xFF2B2B2B),
    Color(0xFF121212),
  ];

  static const _textColors = <Color>[
    Color(0xFF1F1F1F),
    Color(0xFF5B4636),
    Color(0xFFF5EBDC),
    Color(0xFFFFFFFF),
  ];

  late ReaderPaper _paper = widget.paper;

  void _update(ReaderPaper next) {
    setState(() => _paper = next);
    // 纸张（尤其自定义图片）先预解码，进阅读页时首帧就有图，不会先闪一下
    unawaited(precachePaperImage(context, next));
    widget.onChanged(next);
  }

  String _modeLabel(BuildContext context, ReaderPaperMode mode) {
    final l = context.localizations();
    return switch (mode) {
      ReaderPaperMode.theme => l.readerPaperTheme,
      ReaderPaperMode.color => l.readerPaperColor,
      ReaderPaperMode.builtin => l.readerPaperBuiltin,
      ReaderPaperMode.image => l.readerPaperImage,
    };
  }

  String _fitLabel(BuildContext context, ReaderPaperFit fit) {
    final l = context.localizations();
    return switch (fit) {
      ReaderPaperFit.crop => l.readerPaperFitCrop,
      ReaderPaperFit.contain => l.readerPaperFitContain,
      ReaderPaperFit.stretch => l.readerPaperFitStretch,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = context.localizations();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(),
        Text(l.readerPaper, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          children: [
            for (final mode in ReaderPaperMode.values)
              ChoiceChip(
                label: Text(_modeLabel(context, mode)),
                selected: _paper.mode == mode,
                onSelected: (selected) {
                  if (selected) {
                    _update(_paper.copyWith(mode: mode));
                  }
                },
              ),
          ],
        ),
        if (_paper.mode == ReaderPaperMode.color)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 10,
              runSpacing: 6,
              children: [
                for (final color in _paperColors)
                  _dot(
                    color,
                    colorToArgb32(_paper.color) == colorToArgb32(color),
                    () => _update(_paper.copyWith(color: color)),
                  ),
                _customDot(
                  _paper.color,
                  (c) => _update(_paper.copyWith(color: c)),
                ),
              ],
            ),
          ),
        if (_paper.mode == ReaderPaperMode.builtin)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              children: [
                for (final builtin in builtinPapers)
                  ChoiceChip(
                    label: Text(l.readerPaperVineYellow),
                    selected: _paper.builtin == builtin.id,
                    onSelected: (selected) {
                      if (selected) {
                        _update(_paper.copyWith(builtin: builtin.id));
                      }
                    },
                  ),
              ],
            ),
          ),
        if (_paper.mode == ReaderPaperMode.image) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton.icon(
              onPressed: () async {
                final path = await pickPaperImage();
                if (path != null) {
                  final stats = await paperImageStats(path);
                  _update(
                    _paper.copyWith(
                      mode: ReaderPaperMode.image,
                      imagePath: path,
                      imageIsDark: stats.luminance < 0.45,
                      imageColor: stats.color,
                    ),
                  );
                }
              },
              icon: const Icon(Icons.image_rounded),
              label: Text(l.readerPaperPickImage),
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
                    selected: _paper.fit == fit,
                    onSelected: (selected) {
                      if (selected) {
                        _update(_paper.copyWith(fit: fit));
                      }
                    },
                  ),
              ],
            ),
          ),
        ],
        if (_paper.mode != ReaderPaperMode.theme)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _paper.dark,
            title: Text(l.readerPaperDark),
            onChanged: (value) => _update(_paper.copyWith(dark: value)),
          ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _paper.autoTextColor,
          title: Text(l.readerTextColorAuto),
          onChanged: (value) => _update(_paper.copyWith(autoTextColor: value)),
        ),
        if (_paper.mode == ReaderPaperMode.image) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Text(l.readerPaperLetterbox),
                const SizedBox(width: 8),
                for (final color in _paperColors)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _dot(
                      color,
                      colorToArgb32(_paper.letterboxColor) ==
                          colorToArgb32(color),
                      () => _update(_paper.copyWith(letterboxColor: color)),
                    ),
                  ),
              ],
            ),
          ),
          Row(
            children: [
              Text(l.readerPaperBlur),
              Expanded(
                child: Slider(
                  value: _paper.blurSigma.clamp(0, 20),
                  min: 0,
                  max: 20,
                  divisions: 20,
                  label: _paper.blurSigma.toStringAsFixed(0),
                  onChanged: (v) => _update(_paper.copyWith(blurSigma: v)),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Text(l.readerPaperGrayscale),
              Expanded(
                child: Slider(
                  value: _paper.grayscale.clamp(0, 1),
                  min: 0,
                  max: 1,
                  divisions: 10,
                  label: '${(_paper.grayscale * 100).round()}%',
                  onChanged: (v) => _update(_paper.copyWith(grayscale: v)),
                ),
              ),
            ],
          ),
        ],
        if (!_paper.autoTextColor)
          Wrap(
            spacing: 10,
            runSpacing: 6,
            children: [
              for (final color in _textColors)
                _dot(
                  color,
                  colorToArgb32(_paper.textColor) == colorToArgb32(color),
                  () => _update(_paper.copyWith(textColor: color)),
                ),
              _customDot(
                _paper.textColor,
                (c) => _update(_paper.copyWith(textColor: c)),
              ),
            ],
          ),
      ],
    );
  }

  Widget _customDot(Color current, void Function(Color) onPicked) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => _pickColor(current, onPicked),
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const SweepGradient(
            colors: [
              Color(0xFFFF0000),
              Color(0xFFFFFF00),
              Color(0xFF00FF00),
              Color(0xFF00FFFF),
              Color(0xFF0000FF),
              Color(0xFFFF00FF),
              Color(0xFFFF0000),
            ],
          ),
          border: Border.all(color: Colors.black26),
        ),
        child: const Icon(Icons.colorize, size: 18, color: Colors.white),
      ),
    );
  }

  Future<void> _pickColor(Color initial, void Function(Color) onPicked) async {
    var picked = initial;
    final l = context.localizations();
    final result = await showDialog<Color>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.readerTextColor),
        content: SingleChildScrollView(
          child: ColorPicker(
            color: picked,
            enableShadesSelection: false,
            pickersEnabled: const {
              ColorPickerType.primary: true,
              ColorPickerType.wheel: true,
            },
            pickerTypeLabels: {
              ColorPickerType.primary: l.primaryColor,
              ColorPickerType.wheel: l.wheelColor,
            },
            onColorChanged: (c) => picked = c,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(picked),
            child: Text(l.confirm),
          ),
        ],
      ),
    );
    if (result != null) {
      onPicked(result);
    }
  }

  Future<void> _pickCustomTextColor() async {
    var picked = _paper.textColor;
    final l = context.localizations();
    final result = await showDialog<Color>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.readerTextColor),
        content: SingleChildScrollView(
          child: ColorPicker(
            color: picked,
            enableShadesSelection: false,
            pickersEnabled: const {
              ColorPickerType.primary: true,
              ColorPickerType.wheel: true,
            },
            pickerTypeLabels: {
              ColorPickerType.primary: l.primaryColor,
              ColorPickerType.wheel: l.wheelColor,
            },
            onColorChanged: (c) => picked = c,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(picked),
            child: Text(l.confirm),
          ),
        ],
      ),
    );
    if (result != null) {
      _update(_paper.copyWith(textColor: result));
    }
  }

  Widget _dot(Color color, bool selected, VoidCallback onTap) {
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

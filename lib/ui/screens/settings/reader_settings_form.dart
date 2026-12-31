import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/reader_font.dart';
import 'package:masiro/misc/reader_paper.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/screens/settings/reader_paper_settings.dart';
import 'package:masiro/ui/widgets/choice_chip_group.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
import 'package:masiro/ui/widgets/settings_section.dart';

/// 本地阅读设置表单：阅读页设置面板与「更多 → 设置 → 阅读设置」共用。
///
/// 当前值由外层持有，这里只负责展示和回调；怎么保存由外层决定。
class ReaderSettingsForm extends StatefulWidget {
  const ReaderSettingsForm({
    super.key,
    required this.fontSize,
    required this.settings,
    required this.paper,
    required this.onFontSizeChanged,
    required this.onSettingsChanged,
    required this.onPaperChanged,
    this.showPerNovel = false,
  });

  /// null 表示字号还没读出来，先显示加载指示，避免滑块跳动。
  final int? fontSize;
  final ReaderSettings settings;
  final ReaderPaper paper;
  final ValueChanged<int> onFontSizeChanged;
  final ValueChanged<ReaderSettings> onSettingsChanged;
  final ValueChanged<ReaderPaper> onPaperChanged;

  /// 是否显示「仅对本作品生效」（只有阅读页里才有当前作品）。
  final bool showPerNovel;

  @override
  State<ReaderSettingsForm> createState() => _ReaderSettingsFormState();
}

class _ReaderSettingsFormState extends State<ReaderSettingsForm> {
  final _prefs = PreferencesRepository();
  late String _fontFamily = _prefs.readerFontFamily;

  ReaderSettings get _settings => widget.settings;

  void _reloadFont() {
    if (mounted) {
      setState(() => _fontFamily = _prefs.readerFontFamily);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.localizations();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingsSection(
          id: 'reader-font-size',
          title: l.fontSize,
          showDivider: false,
          children: [_buildFontSize()],
        ),
        SettingsSection(
          id: 'reader-spacing',
          title: l.readerSpacing,
          children: _buildSpacing(context),
        ),
        SettingsSection(
          id: 'reader-direction',
          title: l.readerDirection,
          children: _buildDirection(context),
        ),
        if (_settings.direction.isHorizontal)
          SettingsSection(
            id: 'reader-page-turn',
            title: l.readerPageTurn,
            initiallyExpanded: false,
            children: _buildPageTurn(context),
          ),
        SettingsSection(
          id: 'reader-background',
          title: l.readerPaper,
          children: [
            ReaderPaperSettings(
              paper: widget.paper,
              onChanged: widget.onPaperChanged,
            ),
          ],
        ),
        SettingsSection(
          id: 'reader-font',
          title: l.readerFont,
          initiallyExpanded: false,
          children: _buildFont(context),
        ),
        SettingsSection(
          id: 'reader-other',
          title: l.readerOther,
          initiallyExpanded: false,
          children: _buildOther(context),
        ),
      ],
    );
  }

  Widget _buildFontSize() {
    final fontSize = widget.fontSize;
    if (fontSize == null) {
      return const SizedBox(
        height: 48,
        child: Center(
          child: SizedBox(
            width: 16,
            height: 16,
            child: AppLoadingIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    return _SliderRow(
      value: fontSize.toDouble(),
      min: readerMinFontSize.toDouble(),
      max: readerMaxFontSize.toDouble(),
      divisions: readerMaxFontSize - readerMinFontSize,
      valueLabel: '$fontSize',
      onChanged: (value) => widget.onFontSizeChanged(value.round()),
    );
  }

  List<Widget> _buildSpacing(BuildContext context) {
    final l = context.localizations();
    return [
      _SliderRow(
        label: l.readerLineHeight,
        value: _settings.lineHeight,
        min: readerMinLineHeight,
        max: readerMaxLineHeight,
        divisions: ((readerMaxLineHeight - readerMinLineHeight) * 10).round(),
        valueLabel: _settings.lineHeight.toStringAsFixed(1),
        // 去掉浮点误差，存成 1.6 而不是 1.6000000000000001。
        onChanged: (value) => widget.onSettingsChanged(
          _settings.copyWith(lineHeight: (value * 10).round() / 10),
        ),
      ),
      _SliderRow(
        label: l.readerMarginHorizontal,
        value: _settings.horizontalMargin,
        min: 0,
        max: 80,
        divisions: 16,
        valueLabel: '${_settings.horizontalMargin.round()}',
        onChanged: (value) => widget.onSettingsChanged(
          _settings.copyWith(horizontalMargin: value),
        ),
      ),
      _SliderRow(
        label: l.readerMarginVertical,
        value: _settings.verticalMargin,
        min: 0,
        max: 80,
        divisions: 16,
        valueLabel: '${_settings.verticalMargin.round()}',
        onChanged: (value) => widget.onSettingsChanged(
          _settings.copyWith(verticalMargin: value),
        ),
      ),
    ];
  }

  List<Widget> _buildDirection(BuildContext context) {
    final l = context.localizations();
    return [
      ChoiceChipGroup<ReaderDirection>(
        values: ReaderDirection.values,
        selected: _settings.direction,
        labelOf: (direction) => switch (direction) {
          ReaderDirection.vertical => l.readerDirectionVertical,
          ReaderDirection.horizontalLtr => l.readerDirectionLtr,
          ReaderDirection.horizontalRtl => l.readerDirectionRtl,
        },
        // 直排只能左右翻页。
        isEnabled: (direction) =>
            direction.isHorizontal || !_settings.isVerticalWriting,
        onChanged: (direction) => widget.onSettingsChanged(
          _settings.copyWith(direction: direction),
        ),
      ),
      if (_settings.isVerticalWriting)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            l.readerDirectionVerticalWritingHint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 8),
        child: Text(
          l.readerWritingMode,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ),
      ChoiceChipGroup<bool>(
        values: const [false, true],
        selected: _settings.isVerticalWriting,
        labelOf: (vertical) => vertical
            ? l.readerWritingModeVertical
            : l.readerWritingModeHorizontal,
        // 切到该排法惯用的方向：直排从右往左，横排从左往右；之后仍可手动改。
        onChanged: (vertical) => widget.onSettingsChanged(
          _settings.copyWith(
            verticalWriting: vertical,
            direction: vertical
                ? ReaderDirection.horizontalRtl
                : ReaderDirection.horizontalLtr,
          ),
        ),
      ),
      if (widget.showPerNovel)
        _switch(
          title: l.readerDirectionPerNovel,
          hint: l.readerDirectionPerNovelHint,
          value: _settings.perNovel,
          update: (value) => _settings.copyWith(perNovel: value),
        ),
    ];
  }

  List<Widget> _buildPageTurn(BuildContext context) {
    final l = context.localizations();
    final reduceMotion = reduceMotionOf(context);
    return [
      if (reduceMotion) ...[
        Text(
          l.readerPageTurnReduceMotionHint,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        // 动画也可能是系统的「减少动态效果」关掉的，那时应用内开关帮不上忙。
        if (_prefs.reduceMotion)
          TextButton.icon(
            onPressed: () => context.push(
              RoutePath.settings,
              extra: {'showReduceMotion': true},
            ),
            icon: const Icon(Icons.animation_rounded),
            label: Text(l.readerPageTurnReduceMotionOpen),
          ),
        const SizedBox(height: 8),
      ],
      ChoiceChipGroup<ReaderPageTurn>(
        values: ReaderPageTurn.values,
        selected: _settings.pageTurn,
        labelOf: (pageTurn) => switch (pageTurn) {
          ReaderPageTurn.none => l.readerPageTurnNone,
          ReaderPageTurn.instant => l.readerPageTurnInstant,
          ReaderPageTurn.cover => l.readerPageTurnCover,
          ReaderPageTurn.coverFade => l.readerPageTurnCoverFade,
          ReaderPageTurn.curl => l.readerPageTurnCurl,
          ReaderPageTurn.peel => l.readerPageTurnPeel,
          ReaderPageTurn.translate => l.readerPageTurnTranslate,
        },
        onChanged: reduceMotion
            ? null
            : (pageTurn) => widget.onSettingsChanged(
                  _settings.copyWith(pageTurn: pageTurn),
                ),
      ),
      if (!reduceMotion && _settings.pageTurn == ReaderPageTurn.instant)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            l.readerPageTurnInstantHint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
    ];
  }

  List<Widget> _buildFont(BuildContext context) {
    final l = context.localizations();
    return [
      ChoiceChipGroup<String>(
        values: const ['system', 'custom'],
        selected: _fontFamily,
        labelOf: (family) =>
            family == 'custom' ? l.readerFontCustom : l.readerFontSystem,
        onChanged: (family) async {
          setState(() => _fontFamily = family);
          await selectReaderFont(family);
        },
      ),
      ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.file_open_outlined),
        title: Text(l.readerFontImport),
        onTap: () async {
          await importReaderFont();
          _reloadFont();
        },
      ),
      if (_prefs.readerFontFilePath != null)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.delete_outline),
          title: Text(l.readerFontRemove),
          onTap: () async {
            await removeReaderFont();
            _reloadFont();
          },
        ),
    ];
  }

  List<Widget> _buildOther(BuildContext context) {
    final l = context.localizations();
    return [
      _switch(
        title: l.autoNextChapter,
        hint: l.autoNextChapterHint,
        value: _settings.autoNextChapter,
        update: (value) => _settings.copyWith(autoNextChapter: value),
      ),
      _switch(
        title: l.readerAutoDownload,
        hint: l.readerAutoDownloadHint,
        value: _settings.autoDownloadRead,
        update: (value) => _settings.copyWith(autoDownloadRead: value),
      ),
      _switch(
        title: l.readerLongPressImage,
        hint: l.readerLongPressImageHint,
        value: _settings.longPressImage,
        update: (value) => _settings.copyWith(longPressImage: value),
      ),
      _switch(
        title: l.readerShowChapterActions,
        hint: l.readerShowChapterActionsHint,
        value: _settings.showChapterActions,
        update: (value) => _settings.copyWith(showChapterActions: value),
      ),
      _switch(
        title: l.readerShowEndComments,
        hint: l.readerShowEndCommentsHint,
        value: _settings.showEndComments,
        update: (value) => _settings.copyWith(showEndComments: value),
      ),
      _switch(
        title: l.readerAllowTextSelection,
        hint: l.readerAllowTextSelectionHint,
        value: _settings.allowTextSelection,
        update: (value) => _settings.copyWith(allowTextSelection: value),
      ),
      _switch(
        title: l.readerFirstLineIndent,
        hint: l.readerFirstLineIndentHint,
        value: _settings.firstLineIndent,
        update: (value) => _settings.copyWith(firstLineIndent: value),
      ),
      _switch(
        title: l.readerShowOriginalBlank,
        hint: l.readerShowOriginalBlankHint,
        value: _settings.showOriginalBlank,
        update: (value) => _settings.copyWith(showOriginalBlank: value),
      ),
      _switch(
        title: l.volumeKeysPageTurn,
        hint: l.volumeKeysPageTurnHint,
        value: _settings.volumeKeysPageTurn,
        update: (value) => _settings.copyWith(volumeKeysPageTurn: value),
      ),
    ];
  }

  Widget _switch({
    required String title,
    required String hint,
    required bool value,
    required ReaderSettings Function(bool value) update,
  }) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: value,
      title: Text(title),
      subtitle: Text(hint),
      onChanged: (next) => widget.onSettingsChanged(update(next)),
    );
  }
}

/// 名称 + 滑块 + 当前值。
class _SliderRow extends StatelessWidget {
  const _SliderRow({
    this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.valueLabel,
    required this.onChanged,
  });

  final String? label;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String valueLabel;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final label = this.label;
    return Row(
      children: [
        if (label != null) Text(label),
        Expanded(
          child: Slider(
            // 同步/备份带来的值可能超出范围，夹住避免断言失败。
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            label: valueLabel,
            onChanged: onChanged,
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 28),
          child: Text(valueLabel, textAlign: TextAlign.end),
        ),
      ],
    );
  }
}

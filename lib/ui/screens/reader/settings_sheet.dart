import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/reader_paper.dart';
import 'package:masiro/ui/screens/settings/online_reading_settings.dart';
import 'package:masiro/ui/screens/settings/reader_settings_form.dart';

/// 阅读页设置面板的内容：本地设置 + 在线设置两个标签。
class SettingsSheet extends StatefulWidget {
  final int fontSize;
  final ReaderSettings settings;
  final ReaderPaper paper;
  final ValueChanged<int> onFontSizeChanged;
  final ValueChanged<ReaderSettings> onSettingsChanged;
  final ValueChanged<ReaderPaper> onPaperChanged;

  const SettingsSheet({
    super.key,
    required this.fontSize,
    required this.settings,
    required this.paper,
    required this.onFontSizeChanged,
    required this.onSettingsChanged,
    required this.onPaperChanged,
  });

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  // 面板打开后不再随阅读页重建，当前值由这里持有。
  late int _fontSize = widget.fontSize;
  late ReaderSettings _settings = widget.settings;
  late ReaderPaper _paper = widget.paper;

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final localView = SingleChildScrollView(
      padding: const EdgeInsets.only(left: 20, right: 20, bottom: 20),
      child: ReaderSettingsForm(
        fontSize: _fontSize,
        settings: _settings,
        paper: _paper,
        showPerNovel: true,
        onFontSizeChanged: (value) {
          setState(() => _fontSize = value);
          widget.onFontSizeChanged(value);
        },
        onSettingsChanged: (next) {
          setState(() => _settings = next);
          widget.onSettingsChanged(next);
        },
        onPaperChanged: (next) {
          setState(() => _paper = next);
          widget.onPaperChanged(next);
        },
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : MediaQuery.sizeOf(context).height * 9 / 16;
        return DefaultTabController(
          animationDuration: tabAnimationDuration(context),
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

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/app_configuration_repository.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/reader_paper.dart';
import 'package:masiro/ui/screens/settings/online_reading_settings.dart';
import 'package:masiro/ui/screens/settings/reader_settings_form.dart';

/// 阅读设置页（更多 → 设置 → 阅读设置）。
///
/// 与阅读页设置面板共用 [ReaderSettingsForm] 和同一份偏好，
/// 只少了「仅对本作品生效」。
class ReaderSettingsScreen extends StatefulWidget {
  const ReaderSettingsScreen({super.key});

  @override
  State<ReaderSettingsScreen> createState() => _ReaderSettingsScreenState();
}

class _ReaderSettingsScreenState extends State<ReaderSettingsScreen> {
  final PreferencesRepository _prefs = PreferencesRepository();

  int? _fontSize;
  late ReaderSettings _settings = _prefs.loadReaderSettings();
  ReaderPaper _paper = ReaderPaper.load();

  @override
  void initState() {
    super.initState();
    _loadFontSize();
  }

  Future<void> _loadFontSize() async {
    final config =
        await getIt<AppConfigurationRepository>().getAppConfiguration();
    if (mounted) {
      setState(() => _fontSize = config.fontSize);
    }
  }

  Future<void> _saveFontSize(int value) async {
    final repository = getIt<AppConfigurationRepository>();
    final config = await repository.getAppConfiguration();
    await repository.putAppConfiguration(config.copyWith(fontSize: value));
  }

  void _updateSettings(ReaderSettings next) {
    final previous = _settings;
    setState(() => _settings = next);
    readerPageTurnNotifier.value = next.pageTurn;
    readerLongPressImageNotifier.value = next.longPressImage;
    unawaited(_prefs.saveReaderSettings(next, previous: previous));
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return DefaultTabController(
      animationDuration: tabAnimationDuration(context),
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
                    SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                      child: ReaderSettingsForm(
                        fontSize: _fontSize,
                        settings: _settings,
                        paper: _paper,
                        onFontSizeChanged: (value) {
                          setState(() => _fontSize = value);
                          _saveFontSize(value);
                        },
                        onSettingsChanged: _updateSettings,
                        onPaperChanged: (next) {
                          setState(() => _paper = next);
                          next.save();
                        },
                      ),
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
}

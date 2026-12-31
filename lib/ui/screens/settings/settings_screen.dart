import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/tts/tts_platform.dart';
import 'package:masiro/ui/screens/settings/app_links_card.dart';
import 'package:masiro/ui/screens/settings/auto_sign_in_card.dart';
import 'package:masiro/ui/screens/settings/back_exit_card.dart';
import 'package:masiro/ui/screens/settings/backup_card.dart';
import 'package:masiro/ui/screens/settings/blocked_novels_card.dart';
import 'package:masiro/ui/screens/settings/brief_link_card.dart';
import 'package:masiro/ui/screens/settings/cache_card.dart';
import 'package:masiro/ui/screens/settings/desktop_autostart_card.dart';
import 'package:masiro/ui/screens/settings/desktop_close_behavior_card.dart';
import 'package:masiro/ui/screens/settings/eink_page_flash_card.dart';
import 'package:masiro/ui/screens/settings/hide_r17_card.dart';
import 'package:masiro/ui/screens/settings/home_refresh_card.dart';
import 'package:masiro/ui/screens/settings/initial_route_card.dart';
import 'package:masiro/ui/screens/settings/language_card.dart';
import 'package:masiro/ui/screens/settings/logs_card.dart';
import 'package:masiro/ui/screens/settings/notice_push_card.dart';
import 'package:masiro/ui/screens/settings/novel_detail_background_card.dart';
import 'package:masiro/ui/screens/settings/novel_detail_background_top_card.dart';
import 'package:masiro/ui/screens/settings/reader_settings_card.dart';
import 'package:masiro/ui/screens/settings/reduce_motion_card.dart';
import 'package:masiro/ui/screens/settings/theme_card.dart';
import 'package:masiro/ui/screens/settings/tts_settings_card.dart';
import 'package:masiro/ui/screens/settings/update_popup_card.dart';
import 'package:masiro/ui/screens/settings/webdav_sync_card.dart';
import 'package:masiro/ui/screens/settings/zh_variant_card.dart';
import 'package:masiro/ui/widgets/settings_section.dart';

/// 设置页：偏好相关的入口（主题、日志等）。
///
/// 从「更多」页进入，属于二级页面，因此自带返回按钮。
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.showReduceMotion = false});

  /// 打开后直接定位到「无动画模式」开关。
  final bool showReduceMotion;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _reduceMotionKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.showReduceMotion) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _reduceMotionKey.currentContext;
        if (target != null) {
          unawaited(
            Scrollable.ensureVisible(
              target,
              alignment: 0.3,
              duration:
                  motionDuration(context, const Duration(milliseconds: 300)),
              curve: Curves.easeOut,
            ),
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(localizations.settings),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            SettingsSection(
              id: 'settings-appearance',
              persistCollapsed: true,
              title: localizations.settingsGroupAppearance,
              showDivider: false,
              forceExpanded: widget.showReduceMotion,
              children: [
                const ThemeCard(),
                const NovelDetailBackgroundCard(),
                const NovelDetailBackgroundTopCard(),
                ReduceMotionCard(
                  key: _reduceMotionKey,
                  highlighted: widget.showReduceMotion,
                ),
                const EinkPageFlashCard(),
                const LanguageCard(),
              ],
            ),
            SettingsSection(
              id: 'settings-reading',
              persistCollapsed: true,
              title: localizations.settingsGroupReading,
              children: [
                const ReaderSettingsCard(),
                if (isTtsSupported) const TtsSettingsCard(),
                const ZhVariantCard(),
                const HideR17Card(),
                const BlockedNovelsCard(),
              ],
            ),
            SettingsSection(
              id: 'settings-navigation',
              persistCollapsed: true,
              title: localizations.settingsGroupNavigation,
              children: const [
                InitialRouteCard(),
                RememberHomeTabCard(),
                RestoreHomeTabCard(),
                HomeRefreshCard(),
                BackExitCard(),
              ],
            ),
            SettingsSection(
              id: 'settings-links',
              persistCollapsed: true,
              title: localizations.settingsGroupLinks,
              children: [
                const BriefLinkCard(),
                if (isAndroid) const AppLinksCard(),
              ],
            ),
            SettingsSection(
              id: 'settings-account',
              persistCollapsed: true,
              title: localizations.settingsGroupAccount,
              children: const [
                AutoSignInCard(),
                NoticePushCard(),
              ],
            ),
            SettingsSection(
              id: 'settings-data',
              persistCollapsed: true,
              title: localizations.settingsGroupData,
              children: [
                const WebDavSyncCard(),
                const BackupCard(),
                const CacheCard(),
                const UpdatePopupCard(),
                if (isDesktop) const DesktopAutostartCard(),
                if (isDesktop) const DesktopCloseBehaviorCard(),
                const LogsCard(),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

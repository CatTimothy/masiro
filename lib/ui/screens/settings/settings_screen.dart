import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/screens/settings/auto_sign_in_card.dart';
import 'package:masiro/ui/screens/settings/back_exit_card.dart';
import 'package:masiro/ui/screens/settings/brief_link_card.dart';
import 'package:masiro/ui/screens/settings/hide_r17_card.dart';
import 'package:masiro/ui/screens/settings/home_refresh_card.dart';
import 'package:masiro/ui/screens/settings/initial_route_card.dart';
import 'package:masiro/ui/screens/settings/language_card.dart';
import 'package:masiro/ui/screens/settings/logs_card.dart';
import 'package:masiro/ui/screens/settings/reader_settings_card.dart';
import 'package:masiro/ui/screens/settings/theme_card.dart';
import 'package:masiro/ui/screens/settings/zh_variant_card.dart';

/// 设置页：偏好相关的入口（主题、日志等）。
///
/// 从「更多」页进入，属于二级页面，因此自带返回按钮。
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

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
          children: const [
            ThemeCard(),
            InitialRouteCard(),
            HomeRefreshCard(),
            ReaderSettingsCard(),
            HideR17Card(),
            BriefLinkCard(),
            ZhVariantCard(),
            Card(
              clipBehavior: Clip.hardEdge,
              child: ListTile(
                leading: const Icon(Icons.backup_rounded),
                title: Text(context.localizations().backupTitle),
                subtitle: Text(context.localizations().backupExportHint),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push(RoutePath.backup),
              ),
            ),
            AutoSignInCard(),
            BackExitCard(),
            RememberHomeTabCard(),
            RestoreHomeTabCard(),
            LanguageCard(),
            LogsCard(),
          ],
        ),
      ),
    );
  }
}

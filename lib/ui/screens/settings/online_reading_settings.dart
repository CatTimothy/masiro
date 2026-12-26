import 'package:flutter/material.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/ui/screens/settings/site_form_view.dart';

/// 阅读设置里的“在线设置”页：只编辑站点账号，不改本地阅读偏好。
class OnlineReadingSettingsView extends StatelessWidget {
  const OnlineReadingSettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return SiteFormView(
      url: 'https://masiro.me/admin/readingConfig/1/edit',
      note: localizations.readerSettingsOnlineHint,
      submitLabel: localizations.save,
    );
  }
}

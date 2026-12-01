import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/ui/screens/settings/theme_color_card.dart';
import 'package:masiro/ui/screens/settings/theme_mode_card.dart';

/// 主题设置页：主题模式与主题色集中在这里，设置页只保留入口。
class ThemeScreen extends StatelessWidget {
  const ThemeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(localizations.theme),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: const [
            ThemeModeCard(),
            ThemeColorCard(),
          ],
        ),
      ),
    );
  }
}

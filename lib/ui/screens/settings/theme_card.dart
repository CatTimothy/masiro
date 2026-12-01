import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';

/// 设置页里的「主题」入口，点进去是 [ThemeScreen]。
class ThemeCard extends StatelessWidget {
  const ThemeCard({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();

    return Card(
      clipBehavior: Clip.hardEdge,
      child: ListTile(
        onTap: () => context.push(RoutePath.theme),
        leading: const Icon(Icons.palette_outlined),
        title: Text(localizations.theme),
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}

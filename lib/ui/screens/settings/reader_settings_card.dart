import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';

/// 设置页里的「阅读设置」入口，点开进入独立的阅读设置页。
class ReaderSettingsCard extends StatelessWidget {
  const ReaderSettingsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Card(
      clipBehavior: Clip.hardEdge,
      child: ListTile(
        onTap: () => context.push(RoutePath.readerSettings),
        leading: const Icon(Icons.chrome_reader_mode_outlined),
        title: Text(localizations.readerSettings),
        subtitle: Text(localizations.readerFirstLineIndentHint),
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}

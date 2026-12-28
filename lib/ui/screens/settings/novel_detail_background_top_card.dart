import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/bloc/global/novel_detail_background_cubit.dart';
import 'package:masiro/bloc/global/novel_detail_background_top_cubit.dart';
import 'package:masiro/misc/context.dart';

/// 详情页封面背景延伸到顶栏/状态栏。依赖封面背景总开关。
class NovelDetailBackgroundTopCard extends StatelessWidget {
  const NovelDetailBackgroundTopCard({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return BlocBuilder<NovelDetailBackgroundCubit, bool>(
      builder: (context, backgroundEnabled) =>
          BlocBuilder<NovelDetailBackgroundTopCubit, bool>(
        builder: (context, enabled) => Card(
          child: SwitchListTile(
            secondary: const Icon(Icons.vertical_align_top_rounded),
            value: enabled,
            title: Text(localizations.settingsNovelDetailBackgroundTop),
            subtitle: Text(localizations.settingsNovelDetailBackgroundTopHint),
            onChanged: backgroundEnabled
                ? (value) => context
                    .read<NovelDetailBackgroundTopCubit>()
                    .setEnabled(value)
                : null,
          ),
        ),
      ),
    );
  }
}

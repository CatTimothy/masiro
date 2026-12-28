import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/bloc/global/novel_detail_background_cubit.dart';
import 'package:masiro/misc/context.dart';

/// 小说详情页顶部封面背景开关。
class NovelDetailBackgroundCard extends StatelessWidget {
  const NovelDetailBackgroundCard({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return BlocBuilder<NovelDetailBackgroundCubit, bool>(
      builder: (context, enabled) => Card(
        child: SwitchListTile(
          secondary: const Icon(Icons.wallpaper_rounded),
          value: enabled,
          title: Text(localizations.settingsNovelDetailBackground),
          subtitle: Text(localizations.settingsNovelDetailBackgroundHint),
          onChanged: (value) =>
              context.read<NovelDetailBackgroundCubit>().setEnabled(value),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/bloc/global/eink_page_flash_cubit.dart';
import 'package:masiro/bloc/global/reduce_motion_cubit.dart';
import 'package:masiro/misc/context.dart';

/// 电子书翻页闪烁。只在无动画模式开启时显示。
class EinkPageFlashCard extends StatelessWidget {
  const EinkPageFlashCard({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return BlocBuilder<ReduceMotionCubit, bool>(
      builder: (context, reduceMotion) {
        if (!reduceMotion) {
          return const SizedBox.shrink();
        }
        return BlocBuilder<EinkPageFlashCubit, bool>(
          builder: (context, enabled) => Card(
            child: SwitchListTile(
              secondary: const Icon(Icons.flash_on_rounded),
              value: enabled,
              title: Text(localizations.settingsEinkPageFlash),
              subtitle: Text(localizations.settingsEinkPageFlashHint),
              onChanged: (value) =>
                  context.read<EinkPageFlashCubit>().setEnabled(value),
            ),
          ),
        );
      },
    );
  }
}

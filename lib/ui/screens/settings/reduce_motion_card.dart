import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/bloc/global/reduce_motion_cubit.dart';
import 'package:masiro/misc/context.dart';

/// 无动画模式开关。
class ReduceMotionCard extends StatelessWidget {
  const ReduceMotionCard({super.key, this.highlighted = false});

  /// 从别的页面跳过来时标出这一项，并把键盘焦点放在开关上。
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Card(
      color: highlighted
          ? Theme.of(context).colorScheme.secondaryContainer
          : null,
      child: BlocBuilder<ReduceMotionCubit, bool>(
        builder: (context, reduceMotion) => SwitchListTile(
          autofocus: highlighted,
          secondary: const Icon(Icons.motion_photos_off_outlined),
          title: Text(localizations.reduceMotion),
          subtitle: Text(localizations.reduceMotionDescription),
          value: reduceMotion,
          onChanged: (value) =>
              context.read<ReduceMotionCubit>().setReduceMotion(value),
        ),
      ),
    );
  }
}

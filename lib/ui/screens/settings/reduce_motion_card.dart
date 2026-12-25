import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/bloc/global/reduce_motion_cubit.dart';
import 'package:masiro/misc/context.dart';

/// 无动画模式开关。
class ReduceMotionCard extends StatelessWidget {
  const ReduceMotionCard({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Card(
      child: BlocBuilder<ReduceMotionCubit, bool>(
        builder: (context, reduceMotion) => SwitchListTile(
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

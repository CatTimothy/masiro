import 'package:flutter/material.dart';
import 'package:logger/logger.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/debug_tools.dart';

/// 统计「某一段 UI 的 build 实际耗时」。
///
/// 用法：把要测的子树包起来，`name` 会出现在日志里：
/// `build-cost: dialog.toolbar=12ms`
/// 只统计 build（不含 layout/paint），用来确定是哪个组件在拖慢。
class TimedBuild extends StatelessWidget {
  final String name;
  final Widget Function(BuildContext context) builder;

  const TimedBuild({super.key, required this.name, required this.builder});

  @override
  Widget build(BuildContext context) {
    if (!showDebugTools) {
      return builder(context);
    }
    final sw = Stopwatch()..start();
    final child = builder(context);
    final ms = sw.elapsedMicroseconds / 1000.0;
    if (ms >= 1.5 && getIt.isRegistered<Logger>()) {
      getIt<Logger>().i('build-cost: $name=${ms.toStringAsFixed(1)}ms');
    }
    return child;
  }
}

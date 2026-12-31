import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/misc/motion.dart';

void main() {
  const duration = Duration(milliseconds: 300);

  Future<Duration> resolve(
    WidgetTester tester, {
    required bool disableAnimations,
  }) async {
    late Duration result;
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Builder(
          builder: (context) {
            result = motionDuration(context, duration);
            return const SizedBox();
          },
        ),
      ),
    );
    return result;
  }

  testWidgets('无动画模式下时长归零', (tester) async {
    expect(await resolve(tester, disableAnimations: true), Duration.zero);
  });

  testWidgets('正常模式保留原时长', (tester) async {
    expect(await resolve(tester, disableAnimations: false), duration);
  });

  test('只有无动画模式才替换页面转场主题', () {
    expect(pageTransitionsThemeFor(reduceMotion: false), isNull);
    final theme = pageTransitionsThemeFor(reduceMotion: true);
    expect(
      theme?.builders[TargetPlatform.android],
      isA<NoTransitionsBuilder>(),
    );
  });

  testWidgets('标签切换：平时有动画，无动画模式下直接到位', (tester) async {
    for (final reduceMotion in [false, true]) {
      late TabController controller;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(disableAnimations: reduceMotion),
          child: Builder(
            builder: (context) {
              controller = TabController(
                length: 2,
                vsync: tester,
                animationDuration: tabAnimationDuration(context),
              );
              return const SizedBox();
            },
          ),
        ),
      );
      controller.animateTo(1);
      expect(controller.indexIsChanging, !reduceMotion);
      await tester.pumpAndSettle();
      expect(controller.animation!.value, 1);
      controller.dispose();
    }
  });

  testWidgets('展开内容：平时逐渐变高，无动画模式下直接到位', (tester) async {
    for (final reduceMotion in [false, true]) {
      Future<void> pump(double height) => tester.pumpWidget(
            MediaQuery(
              data: MediaQueryData(disableAnimations: reduceMotion),
              child: Align(
                child: Builder(
                  builder: (context) => KeyedSubtree(
                    key: const ValueKey('box'),
                    child: animatedSize(
                      context,
                      SizedBox(width: 10, height: height),
                    ),
                  ),
                ),
              ),
            ),
          );
      double height() => tester.getSize(find.byKey(const ValueKey('box'))).height;
      await pump(10);
      await pump(110);
      await tester.pump(const Duration(milliseconds: 80));
      expect(height(), reduceMotion ? 110 : inExclusiveRange(10, 110));
      await tester.pumpAndSettle();
      expect(height(), 110);
      await tester.pumpWidget(const SizedBox());
    }
  });
}

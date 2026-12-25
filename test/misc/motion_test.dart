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
}

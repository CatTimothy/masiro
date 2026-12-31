import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/misc/step_scroll.dart';

void main() {
  setUpAll(installStepScrollForEasyRefresh);

  Future<ScrollController> pump(
    WidgetTester tester, {
    bool reduceMotion = true,
    Future<void> Function()? onRefresh,
    Future<void> Function()? onLoad,
  }) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final list = ListView.builder(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: 60,
      itemBuilder: (_, index) => SizedBox(
        height: 70,
        child: Card(child: Text('第$index项')),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const StepScrollBehavior(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reduceMotion),
          child: child!,
        ),
        home: Material(
          child: onRefresh == null
              ? list
              : EasyRefresh(
                  onRefresh: onRefresh,
                  onLoad: onLoad,
                  child: list,
                ),
        ),
      ),
    );
    await tester.pump();
    return controller;
  }

  testWidgets('滑动一次翻一屏，落在控件边缘；拖动中不跟手，也没有惯性', (tester) async {
    final controller = await pump(tester);
    final gesture = await tester.startGesture(const Offset(200, 500));
    await gesture.moveBy(const Offset(0, -40));
    await gesture.moveBy(const Offset(0, -60));
    await tester.pump();
    expect(controller.offset, 0);
    await gesture.up();
    await tester.pump();
    // 600 / 70：第 8 项被切断，移到顶端。
    expect(controller.offset, 560);
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);

    await tester.fling(find.byType(ListView), const Offset(0, -200), 3000);
    await tester.pumpAndSettle();
    expect(controller.offset, 1120);
  });

  testWidgets('往回翻原路返回', (tester) async {
    final controller = await pump(tester);
    for (var i = 0; i < 3; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -100));
      await tester.pump();
    }
    expect(controller.offset, 1680);
    for (final expected in [1120, 560, 0]) {
      await tester.drag(find.byType(ListView), const Offset(0, 100));
      await tester.pump();
      expect(controller.offset, expected);
    }
  });

  testWidgets('直接跳到中间再往回翻，也对齐到控件边缘且不漏内容', (tester) async {
    final controller = await pump(tester);
    controller.jumpTo(2100);
    await tester.pump();
    await tester.drag(find.byType(ListView), const Offset(0, 100));
    await tester.pump();
    await tester.pump();
    expect(controller.offset % 70, 0);
    expect(controller.offset, inInclusiveRange(2100 - 600, 2100 - 300));
  });

  testWidgets('翻到底后停住', (tester) async {
    final controller = await pump(tester);
    for (var i = 0; i < 12; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -100));
      await tester.pump();
    }
    expect(controller.offset, controller.position.maxScrollExtent);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('到底后再拖不回弹也不拉伸（$platform）', (tester) async {
      for (final refresh in [false, true]) {
        var loaded = 0;
        final controller = await pump(
          tester,
          onRefresh: refresh ? () async {} : null,
          onLoad: () async => loaded++,
        );
        controller.jumpTo(controller.position.maxScrollExtent);
        await tester.pump();
        final end = controller.offset;
        final gesture = await tester.startGesture(const Offset(200, 500));
        for (var i = 0; i < 10; i++) {
          await gesture.moveBy(const Offset(0, -30));
          await tester.pump(const Duration(milliseconds: 16));
          expect(controller.offset, end);
        }
        expect(find.byType(StretchingOverscrollIndicator), findsNothing);
        await gesture.up();
        await tester.pump();
        expect(controller.offset, end);
        expect(loaded, refresh ? 1 : 0);
        await tester.pumpWidget(const SizedBox());
      }
    }, variant: TargetPlatformVariant.only(platform),);
  }

  testWidgets('关闭无动画模式时照常跟手', (tester) async {
    final controller = await pump(tester, reduceMotion: false);
    final gesture = await tester.startGesture(const Offset(200, 500));
    await gesture.moveBy(const Offset(0, -40));
    await gesture.moveBy(const Offset(0, -60));
    await tester.pump();
    expect(controller.offset, greaterThan(0));
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('EasyRefresh：列表内翻屏，顶端下拉仍然刷新', (tester) async {
    var refreshed = 0;
    final controller = await pump(tester, onRefresh: () async => refreshed++);
    await tester.drag(find.byType(ListView), const Offset(0, -100));
    await tester.pump();
    expect(controller.offset, 560);
    await tester.drag(find.byType(ListView), const Offset(0, 100));
    await tester.pump();
    expect(controller.offset, 0);
    expect(refreshed, 0);
    await tester.drag(find.byType(ListView), const Offset(0, 300));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(refreshed, 1);
  });

  for (final behavior in <ScrollBehavior?>[null, const StepScrollBehavior()]) {
    testWidgets('多行输入框仍可滚动（$behavior）', (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          scrollBehavior: behavior,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: Material(
            child: Center(
              child: TextField(
                maxLines: 3,
                scrollController: controller,
                controller: TextEditingController(text: '行\n' * 40),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final before = controller.offset;
      await tester.drag(find.byType(TextField), const Offset(0, -60));
      await tester.pump();
      expect(controller.offset, greaterThan(before));
    });
  }

  testWidgets('停稳后预建下一屏，翻屏那一帧不再新建一整屏', (tester) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final built = <int>{};
    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const StepScrollBehavior(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Material(
          child: StepPrebuild(
            builder: (context, cacheExtent) => ListView.builder(
              controller: controller,
              cacheExtent: cacheExtent,
              itemCount: 60,
              itemBuilder: (_, index) {
                built.add(index);
                return SizedBox(
                  height: 70,
                  child: Card(child: Text('第$index项')),
                );
              },
            ),
          ),
        ),
      ),
    );
    for (var swipe = 0; swipe < 3; swipe++) {
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      final before = built.length;
      final offset = controller.offset;
      final gesture = await tester.startGesture(const Offset(200, 500));
      await gesture.moveBy(const Offset(0, -40));
      await gesture.moveBy(const Offset(0, -60));
      await gesture.up();
      await tester.pump();
      expect(controller.offset, greaterThan(offset));
      // 只剩默认预建范围（250 像素）内的几项，不再是一整屏。
      expect(built.length - before, lessThanOrEqualTo(4));
    }
    await tester.pumpWidget(const SizedBox());
  });
}

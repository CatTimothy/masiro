import 'dart:async';

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/bloc/global/user/user_state.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/widgets/keyboard_control.dart';
import 'package:masiro/ui/widgets/keyboard_navigation.dart';
import 'package:masiro/ui/widgets/nav_bar.dart';

/// 未登录状态，不碰数据库。
class _FakeUserBloc extends Cubit<UserState> implements UserBloc {
  _FakeUserBloc() : super(const UserState());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late int backs;
  final log = <String>[];

  setUp(() {
    backs = 0;
    log.clear();
  });

  Future<void> pump(WidgetTester tester, Widget body, {Widget? side}) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            KeyboardNavigation(onBack: () => backs++, child: child!),
        home: Scaffold(
          body: Row(
            children: [
              if (side != null) side,
              // 与应用一致：内容在自己的 Navigator 里。
              Expanded(
                child: Navigator(
                  onGenerateRoute: (_) => MaterialPageRoute<void>(
                    builder: (_) => Material(child: body),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget button(String label) => TextButton(
        onPressed: () => log.add(label),
        onLongPress: () => log.add('$label 长按'),
        child: Text(label),
      );

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  Future<String?> activate(WidgetTester tester) async {
    log.clear();
    await press(tester, LogicalKeyboardKey.enter);
    return log.lastOrNull;
  }

  const down = LogicalKeyboardKey.arrowDown;
  const up = LogicalKeyboardKey.arrowUp;
  const left = LogicalKeyboardKey.arrowLeft;
  const right = LogicalKeyboardKey.arrowRight;

  testWidgets('方向键在内容与侧边导航之间移动，Enter 点击', (tester) async {
    await pump(
      tester,
      ListView(
        children: [
          for (final row in ['A', 'B'])
            Row(children: [button('${row}1'), button('${row}2')]),
        ],
      ),
      side: SizedBox(width: 100, child: Column(children: [button('首页')])),
    );
    await press(tester, down);
    expect(await activate(tester), 'A1');
    await press(tester, right);
    expect(await activate(tester), 'A2');
    await press(tester, down);
    expect(await activate(tester), 'B2');
    await press(tester, left);
    expect(await activate(tester), 'B1');
    await press(tester, left);
    expect(await activate(tester), '首页');
    await press(tester, right);
    expect(await activate(tester), 'A1');
  });

  testWidgets('长列表能一路走到底再回来，焦点始终在画面内', (tester) async {
    await pump(
      tester,
      ListView.builder(
        itemCount: 60,
        itemExtent: 80,
        itemBuilder: (_, index) => button('$index'),
      ),
    );
    for (var i = 0; i < 60; i++) {
      await press(tester, down);
      final rect = FocusManager.instance.primaryFocus!.rect;
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(600));
    }
    expect(await activate(tester), '59');
    for (var i = 0; i < 59; i++) {
      await press(tester, up);
    }
    expect(await activate(tester), '0');
  });

  testWidgets('没有控件的长文用方向键和翻页键滚动，不跳过内容', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await pump(
      tester,
      ListView(
        controller: controller,
        children: [
          button('开头'),
          const SizedBox(height: 3000),
          button('结尾'),
        ],
      ),
    );
    await press(tester, down);
    expect(await activate(tester), '开头');
    await press(tester, down);
    expect(controller.offset, inInclusiveRange(1, 600));
    var presses = 0;
    while (controller.position.extentAfter > 0.5 && presses++ < 20) {
      final before = controller.offset;
      await press(tester, down);
      expect(controller.offset - before, lessThanOrEqualTo(600));
    }
    await press(tester, down);
    expect(await activate(tester), '结尾');
    await press(tester, LogicalKeyboardKey.home);
    expect(controller.offset, 0);
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(controller.offset, 540);
    await press(tester, LogicalKeyboardKey.end);
    expect(controller.position.extentAfter, 0);
  });

  testWidgets('弹窗打开时焦点只在弹窗里', (tester) async {
    await pump(tester, Column(children: [button('底层')]));
    final context = tester.element(find.text('底层'));
    unawaited(
      showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(actions: [button('取消'), button('确定')]),
      ),
    );
    await tester.pumpAndSettle();
    await press(tester, down);
    expect(await activate(tester), '取消');
    await press(tester, right);
    expect(await activate(tester), '确定');
    for (final key in [up, down, left, left, up]) {
      await press(tester, key);
      expect(await activate(tester), isNot('底层'));
    }
  });

  testWidgets('看不见或点不到的控件不会得到焦点', (tester) async {
    await pump(
      tester,
      Column(
        children: [
          button('1'),
          IgnorePointer(child: Opacity(opacity: 0, child: button('隐藏'))),
          button('2'),
        ],
      ),
    );
    await press(tester, down);
    await press(tester, down);
    expect(await activate(tester), '2');
  });

  testWidgets('滑块：左右调整，上下离开', (tester) async {
    var value = 0.5;
    await pump(
      tester,
      StatefulBuilder(
        builder: (context, setState) => Column(
          children: [
            button('上'),
            Slider(
              value: value,
              onChanged: (next) => setState(() => value = next),
            ),
            button('下'),
          ],
        ),
      ),
    );
    await press(tester, down);
    await press(tester, down);
    await press(tester, right);
    expect(value, greaterThan(0.5));
    await press(tester, down);
    expect(await activate(tester), '下');
  });

  testWidgets('输入框：左右移动光标，上下离开，Esc 先退出输入', (tester) async {
    final text = TextEditingController(text: 'abc');
    addTearDown(text.dispose);
    await pump(
      tester,
      Column(
        children: [TextField(controller: text), button('下')],
      ),
    );
    await tester.tap(find.byType(TextField));
    await tester.pump();
    text.selection = const TextSelection.collapsed(offset: 3);
    await tester.pump();
    await press(tester, left);
    expect(text.selection.baseOffset, 2);
    await press(tester, down);
    expect(await activate(tester), '下');
    await press(tester, up);
    await press(tester, LogicalKeyboardKey.escape);
    expect(backs, 0);
    await press(tester, LogicalKeyboardKey.escape);
    expect(backs, 1);
  });

  testWidgets('菜单键触发长按', (tester) async {
    await pump(tester, Column(children: [button('1')]));
    await press(tester, down);
    await press(tester, LogicalKeyboardKey.contextMenu);
    expect(log, ['1 长按']);
  });

  testWidgets('KeyboardControl：确认键点击，方向键调整到头后离开', (tester) async {
    var page = 0;
    await pump(
      tester,
      Row(
        children: [
          KeyboardControl(
            onActivate: () => log.add('打开 $page'),
            onAdjust: (forward) {
              final next = page + (forward ? 1 : -1);
              if (next < 0 || next > 1) {
                return false;
              }
              page = next;
              return true;
            },
            child: const SizedBox(width: 100, height: 100),
          ),
          button('右'),
        ],
      ),
    );
    // 空白方块点不到，直接给它焦点。
    Focus.of(
      tester.element(
        find.descendant(
          of: find.byType(KeyboardControl),
          matching: find.byType(SizedBox),
        ),
      ),
    ).requestFocus();
    await tester.pump();
    await press(tester, right);
    expect(await activate(tester), '打开 1');
    await press(tester, right);
    expect(await activate(tester), '右');
  });

  testWidgets('到底后再按下加载更多，没有新内容时不重复；F5 刷新', (tester) async {
    var loads = 0;
    var refreshes = 0;
    await pump(
      tester,
      EasyRefresh(
        onRefresh: () => refreshes++,
        onLoad: () => loads++,
        child: ListView(children: [for (var i = 0; i < 12; i++) button('$i')]),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await press(tester, down);
    }
    expect(loads, 1);
    await press(tester, LogicalKeyboardKey.f5);
    expect(refreshes, 1);
  });

  testWidgets('F6 在导航列表与内容间切换，Ctrl+数字切分页', (tester) async {
    // 头像加载图标一直在转，不能等画面静止。
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> pressKey(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await settle();
    }

    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const tabs = [
      RoutePath.home,
      RoutePath.forum,
      RoutePath.favorites,
      RoutePath.more,
    ];
    final router = GoRouter(
      initialLocation: RoutePath.forum,
      routes: [
        ShellRoute(
          builder: (_, __, child) => Scaffold(
            body: Row(children: [const NavBar(), Expanded(child: child)]),
          ),
          routes: [
            for (final tab in tabs)
              GoRoute(
                path: tab,
                pageBuilder: (_, __) => NoTransitionPage(
                  child: Column(
                    children: [button('$tab 1'), button('$tab 2')],
                  ),
                ),
              ),
          ],
        ),
        GoRoute(path: '/detail', builder: (_, __) => button('详情')),
      ],
    );
    addTearDown(router.dispose);
    String path() => router.routerDelegate.currentConfiguration.uri.path;
    final userBloc = _FakeUserBloc();
    addTearDown(userBloc.close);
    await tester.pumpWidget(
      BlocProvider<UserBloc>.value(
        value: userBloc,
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
          builder: (context, child) => KeyboardNavigation(
            onBack: () => backs++,
            onSelectTab: (index) => router.go(tabs[index]),
            currentTab: () => tabs.indexOf(path()),
            child: child!,
          ),
        ),
      ),
    );
    await settle();
    await pressKey(down);
    await pressKey(down);
    log.clear();
    await pressKey(LogicalKeyboardKey.enter);
    expect(log, ['/forum 2']);

    // 进列表时停在当前分页，再按一次回到原来的控件。
    await pressKey(LogicalKeyboardKey.f6);
    await pressKey(LogicalKeyboardKey.f6);
    log.clear();
    await pressKey(LogicalKeyboardKey.enter);
    expect(log, ['/forum 2']);
    await pressKey(LogicalKeyboardKey.f6);
    await pressKey(down);
    await pressKey(LogicalKeyboardKey.enter);
    expect(path(), RoutePath.favorites);

    Future<void> pressCtrl(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await settle();
    }

    await pressCtrl(LogicalKeyboardKey.digit4);
    expect(path(), RoutePath.more);

    // 导航列表被其它页面盖住时不切换。
    unawaited(router.push('/detail'));
    await settle();
    await pressCtrl(LogicalKeyboardKey.digit1);
    expect(find.text('详情'), findsOneWidget);
  });
}

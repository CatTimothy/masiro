import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/home_revisit_notifier.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/responsive.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/scroll_reset_notifier.dart';

class NavBar extends StatefulWidget {
  const NavBar({super.key});

  @override
  State<NavBar> createState() => _NavBarState();
}

class _NavBarState extends State<NavBar> {
  DateTime? _lastTapAt;
  int? _lastTapIndex;

  /// 同一 tab 在 300ms 内点两次才算双击。
  bool _isDoubleTap(int index) {
    final now = DateTime.now();
    final isDouble = _lastTapIndex == index &&
        _lastTapAt != null &&
        now.difference(_lastTapAt!).inMilliseconds < 300;
    _lastTapAt = isDouble ? null : now;
    _lastTapIndex = index;
    return isDouble;
  }

  void _onDestinationSelected(index) {
    // 双击已选中的 tab：回到顶部，已在顶部则刷新。
    final current = _calculateSelectedIndex(context);
    if (current == index) {
      if (!_isDoubleTap(index)) {
        return; // 单击已选中的 tab 不做任何事
      }
      final key = switch (index) {
        0 => 'home',
        1 => 'favorites',
        _ => 'more',
      };
      ScrollResetNotifier.instance.trigger(key);
      return;
    }
    switch (index) {
      case 0:
        context.go(RoutePath.home);
        notifyHomeRevisited();
      case 1:
        context.go(RoutePath.favorites);
      case 2:
        context.go(RoutePath.more);
    }
  }

  int? _calculateSelectedIndex(BuildContext context) {
    final String location = GoRouterState.of(context).uri.path;
    if (location.startsWith(RoutePath.home)) {
      return 0;
    }
    if (location.startsWith(RoutePath.favorites)) {
      return 1;
    }
    if (location.startsWith(RoutePath.more)) {
      return 2;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    // 横屏/大屏用左侧导航栏，竖屏用底部导航。
    return isDesktop || isWideLayout(context)
        ? buildNavigationRail(context)
        : buildNavigationBar(context);
  }

  Widget buildNavigationRail(BuildContext context) {
    final localizations = context.localizations();
    // 让第一个图标/文字的顶部与右侧页面标题的下沿对齐。
    if (isDesktop) {
      return Center(child: NavigationRail(
      destinations: [
        NavigationRailDestination(
          icon: const Icon(Icons.receipt_long_outlined),
          selectedIcon: const Icon(Icons.receipt_long),
          label: Text(localizations.home),
        ),
        NavigationRailDestination(
          icon: const Icon(Icons.favorite_outline_outlined),
          selectedIcon: const Icon(Icons.favorite),
          label: Text(localizations.favorites),
        ),
        NavigationRailDestination(
          icon: const Icon(Icons.more_horiz_rounded),
          selectedIcon: const Icon(Icons.more_horiz_rounded),
          label: Text(localizations.more),
        ),
      ],
        labelType: NavigationRailLabelType.all,
        selectedIndex: _calculateSelectedIndex(context),
        onDestinationSelected: _onDestinationSelected,
      ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 56),
      child: NavigationRail(
        destinations: [
          NavigationRailDestination(
            icon: const Icon(Icons.receipt_long_outlined),
            selectedIcon: const Icon(Icons.receipt_long),
            label: Text(localizations.home),
          ),
          NavigationRailDestination(
            icon: const Icon(Icons.favorite_outline_outlined),
            selectedIcon: const Icon(Icons.favorite),
            label: Text(localizations.favorites),
          ),
          NavigationRailDestination(
            icon: const Icon(Icons.more_horiz_rounded),
            selectedIcon: const Icon(Icons.more_horiz_rounded),
            label: Text(localizations.more),
          ),
        ],
        labelType: NavigationRailLabelType.all,
        selectedIndex: _calculateSelectedIndex(context),
        onDestinationSelected: _onDestinationSelected,
      ),
    );
  }

  Widget buildNavigationBar(BuildContext context) {
    final localizations = context.localizations();
    // Scaffold.extendBody 后导航栏会贴到最底部，这里补上手势条高度，
    // 让图标不被系统手势条压住，同时内容可以滚到手势条下面。
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: NavigationBar(
      onDestinationSelected: _onDestinationSelected,
      selectedIndex: _calculateSelectedIndex(context) ?? 0,
      destinations: [
        NavigationDestination(
          icon: const Icon(Icons.receipt_long_outlined),
          selectedIcon: const Icon(Icons.receipt_long),
          label: localizations.home,
        ),
        NavigationDestination(
          icon: const Icon(Icons.favorite_outline_outlined),
          selectedIcon: const Icon(Icons.favorite),
          label: localizations.favorites,
        ),
        NavigationDestination(
          icon: const Icon(Icons.more_horiz_rounded),
          selectedIcon: const Icon(Icons.more_horiz_rounded),
          label: localizations.more,
        ),
      ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/back_exit_handler.dart';
import 'package:masiro/misc/deep_link_handler.dart';
import 'package:masiro/misc/favorites_revisit_notifier.dart';
import 'package:masiro/misc/home_revisit_notifier.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/responsive.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/tray_icon.dart';
import 'package:masiro/ui/widgets/adaptive_status_bar_style.dart';
import 'package:masiro/ui/widgets/nav_bar.dart';

bool _systemTrayInitialized = false;

class RouterOutletWithNavBar extends StatefulWidget {
  const RouterOutletWithNavBar({required this.child, super.key});

  /// The widget to display in the body of the Scaffold.
  final Widget child;

  @override
  State<RouterOutletWithNavBar> createState() => _RouterOutletWithNavBarState();
}

class _RouterOutletWithNavBarState extends State<RouterOutletWithNavBar> {
  String? _lastPath;

  @override
  void initState() {
    super.initState();
    _initSystemTray();
    registerBackHandler();
    registerDeepLinkHandler();
  }

  @override
  Widget build(BuildContext context) {
    // 从详情/阅读等页面返回首页时也触发一次「回访」，交给首页按频率决定刷新。
    final path = GoRouterState.of(context).uri.path;
    if (_lastPath != null && _lastPath != path) {
      if (path == RoutePath.home) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => notifyHomeRevisited(),
        );
      } else if (path == RoutePath.favorites) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => notifyFavoritesRevisited(),
        );
      }
    }
    _lastPath = path;

    shellContext = context;
    final wide = isDesktop || isWideLayout(context);
    return Scaffold(
      bottomNavigationBar:
          isMobilePhone && !wide ? const NavBar() : null,
      body: wide
          ? Row(
              children: [
                const NavBar(),
                const VerticalDivider(
                  thickness: 0.0,
                  width: 1.0,
                ),
                Expanded(child: Center(child: widget.child)),
              ],
            )
          : Column(
              children: [
                const AdaptiveStatusBarStyle(),
                Expanded(child: widget.child),
              ],
            ),
    );
  }

  void _initSystemTray() {
    if (!isDesktop) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_systemTrayInitialized) {
        return;
      }
      initSystemTray(context);
      _systemTrayInitialized = true;
    });
  }
}

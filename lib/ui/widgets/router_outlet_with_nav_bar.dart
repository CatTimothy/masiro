import 'package:flutter/material.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/home_revisit_notifier.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/responsive.dart';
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
  DateTime? _lastBackAt;

  @override
  void initState() {
    super.initState();
    _initSystemTray();
  }

  /// 返回键：开启「连按两次退出」时需要 2 秒内再按一次。
  void _handleBack(BuildContext context) {
    if (!PreferencesRepository().doubleBackToExit) {
      SystemNavigator.pop();
      return;
    }
    final now = DateTime.now();
    if (_lastBackAt != null &&
        now.difference(_lastBackAt!) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBackAt = now;
    context.localizations().pressAgainToExit.toast();
  }

  @override
  Widget build(BuildContext context) {
    // 从详情/阅读等页面返回首页时也触发一次「回访」，交给首页按频率决定刷新。
    final path = GoRouterState.of(context).uri.path;
    if (_lastPath != null &&
        _lastPath != path &&
        path == RoutePath.home) {
      WidgetsBinding.instance.addPostFrameCallback((_) => notifyHomeRevisited());
    }
    _lastPath = path;

    final wide = isDesktop || isWideLayout(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          return;
        }
        _handleBack(context);
      },
      child: Scaffold(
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

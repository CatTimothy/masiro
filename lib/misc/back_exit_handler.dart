import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/toast.dart';

/// 由外壳组件在 build 时填入，供返回键提示使用。
BuildContext? shellContext;

/// 由 main 在创建路由器后填入。
GoRouter? appRouter;

const _rootPaths = ['/home', '/favorites', '/more'];

const _backChannel = MethodChannel('com.qingnovel.masiro/back');

DateTime? _lastBackAt;

/// 接收原生返回键，按设置决定是否退出。
void registerBackHandler() {
  _backChannel.setMethodCallHandler((call) async {
    if (call.method != 'onBack') {
      return false;
    }
    // 不在根页面时，先返回上一页。
    final path = appRouter?.routerDelegate.currentConfiguration.uri.path;
    if (path != null && !_rootPaths.contains(path)) {
      appRouter?.pop();
      return false;
    }
    if (!PreferencesRepository().doubleBackToExit) {
      return true; // 关闭该功能：直接退出
    }
    final now = DateTime.now();
    if (_lastBackAt != null &&
        now.difference(_lastBackAt!) < const Duration(seconds: 2)) {
      return true;
    }
    _lastBackAt = now;
    final context = shellContext;
    if (context != null && context.mounted) {
      context.localizations().pressAgainToExit.toast();
    }
    return false;
  });
}

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:isar/isar.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/toast.dart';

/// 由外壳组件在 build 时填入，供返回键提示使用。
BuildContext? shellContext;

/// 由 main 在创建路由器后填入。
GoRouter? appRouter;

const _homePath = '/home'; // ignore: unused_element

const _backChannel = MethodChannel('com.qingnovel.masiro/back');

DateTime? _lastBackAt;

/// 首页是否已完成首次加载；未完成时禁止退出。
bool homeReady = false;

/// 接收原生返回键，按设置决定是否退出。
void registerBackHandler() {
  _backChannel.setMethodCallHandler((call) async {
    if (call.method != 'onBack') {
      return false;
    }
    return handleBack();
  });
  // 鸿蒙等平台没有原生返回通道：走 Flutter 的 didPopRoute。
  WidgetsBinding.instance.addObserver(_BackObserver());
}

/// 统一的返回处理：返回 true 表示「退出应用」。
Future<bool> handleBack() async {
  final router = appRouter;
  // 能返回上一页就先返回（详情/历史/搜索等）。
  if (router != null && router.canPop()) {
    router.pop();
    return false;
  }
  // 其它 tab 或未知路径：先回首页。
  final path = router?.routerDelegate.currentConfiguration.uri.path;
  if (path != null && path != '/home') {
    router?.go('/home');
    return false;
  }
  if (!homeReady) {
    return false; // 首页还没加载完，先不退出，避免进程被强杀
  }
  if (!PreferencesRepository().doubleBackToExit) {
    await _closeDatabase();
    return true; // 关闭该功能：直接退出
  }
  final now = DateTime.now();
  if (_lastBackAt != null &&
      now.difference(_lastBackAt!) < const Duration(seconds: 2)) {
    await _closeDatabase();
    return true;
  }
  _lastBackAt = now;
  final context = shellContext;
  if (context != null && context.mounted) {
    context.localizations().pressAgainToExit.toast();
  }
  return false;
}

/// 没有原生返回通道时，Flutter 会把系统返回转成 didPopRoute。
class _BackObserver with WidgetsBindingObserver {
  @override
  Future<bool> didPopRoute() async {
    final shouldExit = await handleBack();
    if (shouldExit) {
      await SystemNavigator.pop();
    }
    // 已处理：不要再让框架执行默认的 pop。
    return true;
  }
}

/// 退出前关闭 Isar，释放文件锁；否则下次启动要等锁超时（约 10 秒）。
Future<void> _closeDatabase() async {
  try {
    if (getIt.isRegistered<Isar>()) {
      await getIt<Isar>().close();
    }
  } catch (_) {
    // 关闭失败不影响退出
  }
}

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/toast.dart';

/// 由外壳组件在 build 时填入，供返回键提示使用。
BuildContext? shellContext;

const _backChannel = MethodChannel('com.qingnovel.masiro/back');

DateTime? _lastBackAt;

/// 接收原生返回键，按设置决定是否退出。
void registerBackHandler() {
  _backChannel.setMethodCallHandler((call) async {
    if (call.method != 'onBack') {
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

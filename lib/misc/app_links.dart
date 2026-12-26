import 'package:flutter/services.dart';
import 'package:logger/logger.dart';
import 'package:masiro/di/get_it.dart';

const _channel = MethodChannel('com.qingnovel.masiro/files');

/// 其他应用里的真白萌链接是否已允许由本应用打开（仅 Android 12 及以上）。
///
/// 旧系统由系统弹出「打开方式」选择，查不到状态，返回 null。
Future<bool?> appLinksEnabled() async {
  try {
    return await _channel.invokeMethod<bool>('appLinksEnabled');
  } catch (error) {
    _logFailure('query', error);
    return null;
  }
}

/// 打开系统的「默认打开」设置页。
///
/// 站点没有部署 assetlinks.json，系统不允许应用自己开启，只能由用户勾选。
Future<bool> openAppLinksSettings() async {
  try {
    return await _channel.invokeMethod<bool>('openAppLinksSettings') ?? false;
  } catch (error) {
    _logFailure('open settings', error);
    return false;
  }
}

void _logFailure(String action, Object error) {
  if (getIt.isRegistered<Logger>()) {
    getIt<Logger>().w('app links $action failed: $error');
  }
}

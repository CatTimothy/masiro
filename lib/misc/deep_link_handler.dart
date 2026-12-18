import 'dart:async';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/back_exit_handler.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/sign_in_notifier.dart';
import 'package:masiro/misc/toast.dart';

const _channel = MethodChannel('com.qingnovel.masiro/deeplink');
const _shortcutChannel = MethodChannel('com.qingnovel.masiro/shortcut');

/// 由 main 在创建路由器后填入。
GoRouter? deepLinkRouter;

/// 处理桌面长按快捷方式（masiro://history 等）。
Future<void> registerDeepLinkHandler() async {
  // 桌面快捷方式只有 Android 侧实现了原生通道；鸿蒙等平台直接跳过，
  // 否则 invokeMethod 会抛 MissingPluginException（日志里会显示为未捕获错误）。
  if (isOhos) {
    await _applyOhosShortcut();
    return;
  }
  if (!isAndroid) {
    return;
  }
  _channel.setMethodCallHandler((call) async {
    if (call.method == 'onDeepLink') {
      await _handle(call.arguments as String?);
    }
  });
  // 冷启动：稍等路由器就绪再取初始链接。
  await Future<void>.delayed(const Duration(milliseconds: 600));
  try {
    final initial = await _channel.invokeMethod<String>('getInitialLink');
    await _handle(initial);
  } on MissingPluginException {
    return;
  }
}

Future<void> _handle(String? link) async {
  if (link == null || link.isEmpty) {
    return;
  }
  final uri = Uri.tryParse(link);
  final router = deepLinkRouter;
  if (uri == null || router == null) {
    return;
  }
  // 统一先把首页建起来，等待 shell 挂载后再切到目标页，避免白屏。
  router.go(RoutePath.home);
  await Future<void>.delayed(const Duration(milliseconds: 800));

  switch (uri.host) {
    case 'history':
      unawaited(router.push(RoutePath.history));
    case 'favorites':
      router.go(RoutePath.favorites);
    case 'signin':
      final count = await getIt<UserRepository>().signInAllAccounts();
      final context = shellContext;
      if (context != null && context.mounted) {
        count > 0
            ? context.localizations().autoSignInDone(count).toast()
            : context.localizations().signInNothingToDo.toast();
      }
    default:
      break;
  }
}


/// 鸿蒙桌面快捷方式：EntryAbility 把目标页面放在 want.parameters 里，
/// 启动后通过通道取回并跳转。
Future<void> _applyOhosShortcut() async {
  _shortcutChannel.setMethodCallHandler((call) async {
    if (call.method == 'onShortcut') {
      await _handleShortcut(call.arguments as String?);
    }
  });
  try {
    final route = await _shortcutChannel.invokeMethod<String>(
      'getInitialRoute',
    );
    await _handleShortcut(route);
  } on MissingPluginException {
    // 通道不存在时忽略。
  }
}

Future<void> _handleShortcut(String? route) async {
  final router = deepLinkRouter;
  if (route == null || route.isEmpty || router == null) {
    return;
  }
  switch (route) {
    case 'history':
      unawaited(router.push(RoutePath.history));
    case 'favorites':
      router.go(RoutePath.favorites);
    case 'signin':
      // 先回首页，确保签到结果能在界面上看到，再执行签到。
      router.go(RoutePath.home);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await getIt<UserRepository>().signInAllAccounts();
      notifySignInFinished();
      final context = shellContext;
      if (context != null && context.mounted) {
        context.localizations().autoSignInDone(1).toast();
      }
  }
}

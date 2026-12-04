import 'dart:async';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/back_exit_handler.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/toast.dart';

const _channel = MethodChannel('com.qingnovel.masiro/deeplink');

/// 由 main 在创建路由器后填入。
GoRouter? deepLinkRouter;

/// 处理桌面长按快捷方式（masiro://history 等）。
Future<void> registerDeepLinkHandler() async {
  _channel.setMethodCallHandler((call) async {
    if (call.method == 'onDeepLink') {
      await _handle(call.arguments as String?);
    }
  });
  // 冷启动：稍等路由器就绪再取初始链接。
  await Future<void>.delayed(const Duration(milliseconds: 600));
  final initial = await _channel.invokeMethod<String>('getInitialLink');
  await _handle(initial);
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
  unawaited(router.go(RoutePath.home));
  await Future<void>.delayed(const Duration(milliseconds: 800));

  switch (uri.host) {
    case 'history':
      router.push(RoutePath.history);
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

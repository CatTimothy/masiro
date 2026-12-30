import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/notice_notification_service.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/app_target.dart';
import 'package:masiro/misc/back_exit_handler.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/desktop_notification_service.dart';
import 'package:masiro/misc/masiro_link_target.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/sign_in_notifier.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/tts/tts_bookmark.dart';
import 'package:masiro/tts/tts_widget_service.dart';

const _channel = MethodChannel('com.qingnovel.masiro/deeplink');
const _shortcutChannel = MethodChannel('com.qingnovel.masiro/shortcut');

/// 由 main 在创建路由器后填入。
GoRouter? deepLinkRouter;

/// 处理桌面长按快捷方式（masiro://history 等）以及 iOS 通知点击。
Future<void> registerDeepLinkHandler() async {
  if (isDesktop) {
    DesktopNotificationService.instance.onOpenTarget = openAppTarget;
  }
  // 鸿蒙桌面快捷方式和卡片点击走单独的 shortcut 通道。
  if (isOhos) {
    await _applyOhosShortcut();
    return;
  }
  if (!isAndroid && !isIOS) {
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

Future<void> handleMasiroDeepLink(String? link) => _handle(link);

Future<void> _handle(String? link) async {
  if (link == null || link.isEmpty) {
    return;
  }
  getIt<Logger>().i('incoming link: $link');
  final uri = Uri.tryParse(link);
  final router = deepLinkRouter;
  if (uri == null || router == null) {
    return;
  }
  final isHttpLink = uri.scheme == 'http' || uri.scheme == 'https';
  if (isHttpLink && !isMasiroInternalUrl(link)) {
    return;
  }

  // 同步/下载卡片点击：先打开对应父页面，再进入目标页；这样返回键
  // 会回到首页/收藏，而不是退出或回到别的页面。
  if (uri.host == AppTarget.syncTasks ||
      uri.host == AppTarget.downloads ||
      uri.host == AppTarget.noticePush) {
    await _openTarget(router, uri.host);
    return;
  }
  if (uri.host == 'notice') {
    await NoticeNotificationService.instance.handlePayload(
      uri.queryParameters['payload'],
    );
    return;
  }
  if (uri.host == 'notices') {
    await NoticeNotificationService.instance.handlePayload(
      jsonEncode(<String, Object>{'v': 1, 'openNoticeCenter': true}),
    );
    return;
  }
  // TTS 卡片控制和继续播放不能先绕首页：否则会重载 WebView，
  // 造成卡片按钮跳到首页、首页卡顿，以及继续播放延迟。
  if (uri.host == 'tts') {
    if (uri.path == '/control') {
      getIt<Logger>().i(
        'tts control: ${uri.queryParameters['command'] ?? ''}',
      );
      await TtsWidgetService.instance.handleCommand(
        uri.queryParameters['command'] ?? '',
      );
      return;
    }
    if (uri.path == '/resume') {
      await _resumeTts(router);
      return;
    }
  }

  // 统一先把首页建起来，等待 shell 挂载后再切到目标页，避免白屏。
  router.go(RoutePath.home);
  await Future<void>.delayed(const Duration(milliseconds: 800));
  if (isHttpLink) {
    await _handleMasiroHttp(router, link);
    return;
  }

  switch (uri.host) {
    case 'home':
      break;
    case 'history':
      unawaited(router.push(RoutePath.history));
    case 'favorites': {
      final page = int.tryParse(uri.queryParameters['page'] ?? '');
      router.go(
        page == null ? RoutePath.favorites : '${RoutePath.favorites}?page=$page',
      );
    }
    case 'novel': {
      final novelId = int.tryParse(
        uri.queryParameters['novel_id'] ?? uri.queryParameters['novelId'] ?? '',
      );
      if (novelId != null && novelId > 0) {
        unawaited(router.push(RoutePath.novel, extra: {'novelId': novelId}));
      }
    }
    case 'forum': {
      final forumId = int.tryParse(
        uri.queryParameters['forum_id'] ?? uri.queryParameters['forumId'] ?? '',
      );
      if (forumId != null && forumId > 0) {
        unawaited(
          router.push(RoutePath.forumDetail, extra: {'forumId': forumId}),
        );
      }
    }
    case 'post': {
      final postId = int.tryParse(
        uri.queryParameters['post_id'] ?? uri.queryParameters['postId'] ?? '',
      );
      if (postId != null && postId > 0) {
        unawaited(router.push(RoutePath.forumPost, extra: {'postId': postId}));
      }
    }
    case 'reader': {
      final novelId = int.tryParse(
        uri.queryParameters['novel_id'] ?? uri.queryParameters['novelId'] ?? '',
      );
      final chapterId = int.tryParse(
        uri.queryParameters['chapter_id'] ??
            uri.queryParameters['chapterId'] ??
            '',
      );
      if (novelId != null &&
          novelId > 0 &&
          chapterId != null &&
          chapterId > 0) {
        unawaited(
          router.push(
            RoutePath.reader,
            extra: {'novelId': novelId, 'chapterId': chapterId},
          ),
        );
      }
    }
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

Future<void> _resumeTts(GoRouter router) async {
  final bookmark = await TtsBookmarkStore.instance.load();
  getIt<Logger>().i(
    'tts resume bookmark novel=${bookmark?.novelId ?? 0} '
    'chapter=${bookmark?.chapterId ?? 0} '
    'page=${bookmark?.pageIndex ?? 0}',
  );
  if (bookmark == null) {
    final context = shellContext;
    if (context != null && context.mounted) {
      '暂无可继续播放的听书'.toast();
    }
    return;
  }
  await router.push(
    RoutePath.reader,
    extra: <String, Object?>{
      'novelId': bookmark.novelId,
      'chapterId': bookmark.chapterId,
      'novelTitle': bookmark.novelTitle,
      'coverUrl': bookmark.coverUrl,
      'ttsPageIndex': bookmark.pageIndex,
      'ttsPosition': bookmark.position,
      'ttsResume': true,
    },
  );
}

Future<void> _handleMasiroHttp(GoRouter router, String link) async {
  final target = masiroLinkTargetFromUrl(link);
  if (target != null) {
    if (target.location == RoutePath.home) {
      return;
    }
    unawaited(router.push(target.location, extra: target.extra));
    return;
  }
  final chapterId = chapterIdFromUrl(link);
  if (chapterId != null) {
    var novelIdForChapter = int.tryParse(
      Uri.tryParse(link)?.queryParameters['novel_id'] ?? '',
    );
    if (novelIdForChapter == null || novelIdForChapter <= 0) {
      try {
        novelIdForChapter = await getIt<MasiroRepository>()
            .resolveNovelIdForChapter(chapterId);
      } catch (_) {
        novelIdForChapter = null;
      }
    }
    if (novelIdForChapter != null && novelIdForChapter > 0) {
      unawaited(
        router.push(
          RoutePath.reader,
          extra: {
            'novelId': novelIdForChapter,
            'chapterId': chapterId,
          },
        ),
      );
    } else {
      unawaited(
        router.push(RoutePath.webView, extra: {'url': link}),
      );
    }
    return;
  }
  unawaited(router.push(RoutePath.webView, extra: {'url': link}));
}

/// 桌面原生通知点击时调用。
Future<void> openAppTarget(String? target) async {
  final router = deepLinkRouter;
  if (router == null || target == null || target.isEmpty) {
    return;
  }
  final uri = Uri.tryParse(target.trim());
  if (uri != null && uri.host == 'notice') {
    await NoticeNotificationService.instance.handlePayload(
      uri.queryParameters['payload'],
    );
    return;
  }
  if (uri != null && uri.host == 'notices') {
    await NoticeNotificationService.instance.handlePayload(
      jsonEncode(<String, Object>{'v': 1, 'openNoticeCenter': true}),
    );
    return;
  }
  final normalized = _normalizeTarget(target);
  if (normalized == AppTarget.syncTasks ||
      normalized == AppTarget.downloads ||
      normalized == AppTarget.noticePush) {
    await _openTarget(router, normalized);
  }
}

Future<void> _openTarget(GoRouter router, String target) async {
  final currentPath = router.routerDelegate.currentConfiguration.uri.path;
  switch (target) {
    case AppTarget.syncTasks:
      if (currentPath == RoutePath.syncTasks) {
        return;
      }
      router.go(RoutePath.home);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      unawaited(router.push(RoutePath.syncTasks));
    case AppTarget.downloads:
      if (currentPath == RoutePath.downloads) {
        return;
      }
      router.go(RoutePath.favorites);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      unawaited(router.push(RoutePath.downloads));
    case AppTarget.noticePush:
      if (currentPath == RoutePath.noticePush) {
        return;
      }
      router.go(RoutePath.home);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      unawaited(router.push(RoutePath.noticePush));
  }
}

String _normalizeTarget(String raw) {
  final value = raw.trim();
  if (value.startsWith('masiro://')) {
    return Uri.tryParse(value)?.host ?? value;
  }
  if (value == RoutePath.syncTasks) {
    return AppTarget.syncTasks;
  }
  if (value == RoutePath.downloads) {
    return AppTarget.downloads;
  }
  if (value == RoutePath.noticePush) {
    return AppTarget.noticePush;
  }
  return value;
}

/// 鸿蒙桌面快捷方式/卡片：EntryAbility 把目标页面放在 want.parameters 里，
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
    getIt<Logger>().i('initial ohos route: ${route ?? ''}');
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
  getIt<Logger>().i('incoming shortcut route: $route');
  if (route.startsWith('masiro://') ||
      route.startsWith('http://') ||
      route.startsWith('https://')) {
    await _handle(route);
    return;
  }
  final target = _normalizeTarget(route);
  if (target == AppTarget.syncTasks ||
      target == AppTarget.downloads ||
      target == AppTarget.noticePush) {
    await _openTarget(router, target);
    return;
  }
  switch (target) {
    case 'history':
      unawaited(router.push(RoutePath.history));
    case 'favorites':
      router.go(RoutePath.favorites);
    case 'signin':
      // 先回首页，确保签到结果能在界面上看到，再执行签到。
      router.go(RoutePath.home);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      final count = await getIt<UserRepository>().signInAllAccounts();
      notifySignInFinished();
      final context = shellContext;
      if (context != null && context.mounted) {
        count > 0
            ? context.localizations().autoSignInDone(count).toast()
            : context.localizations().signInNothingToDo.toast();
      }
  }
}

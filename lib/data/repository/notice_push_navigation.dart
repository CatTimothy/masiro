import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/notice_center.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/back_exit_handler.dart';
import 'package:masiro/misc/deep_link_handler.dart';
import 'package:masiro/misc/masiro_link_target.dart';
import 'package:masiro/misc/router.dart';

/// 点击消息通知后的落地页：先切到通知所属账号，再打开消息中心或具体内容。
class NoticePushNavigation {
  const NoticePushNavigation._();

  static Future<void> handlePayload(Map<String, dynamic> payload) async {
    final router = deepLinkRouter;
    if (router == null) {
      return;
    }
    await _waitForShell();
    final accountId = (payload['accountId'] as num?)?.toInt();
    await _switchAccount(accountId);
    final openCenter = payload['openNoticeCenter'] == true;
    final tab = _parseTab(payload['tab']);
    if (openCenter) {
      await _openNotices(router, tab);
      return;
    }
    final single = payload['single'] == true;
    final event = payload['event'] is Map
        ? Map<String, dynamic>.from(payload['event'] as Map)
        : null;
    if (!single || event == null) {
      await _openNotices(router, tab);
      return;
    }
    final targetTab = tab ?? NoticeTab.novelUpdate;
    await _goHome(router);
    switch (targetTab) {
      case NoticeTab.novelUpdate:
        await _openNovelUpdate(router, event);
        return;
      case NoticeTab.system:
        await _openSystem(router, event);
        return;
      case NoticeTab.reply:
        await _openReply(router, event);
        return;
    }
  }

  static NoticeTab? _parseTab(Object? raw) {
    return switch ('$raw') {
      'novelUpdate' => NoticeTab.novelUpdate,
      'system' => NoticeTab.system,
      'reply' => NoticeTab.reply,
      _ => null,
    };
  }

  static Future<void> _waitForShell() async {
    for (var i = 0; i < 30; i++) {
      if (shellContext != null) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  static Future<void> _switchAccount(int? accountId) async {
    if (accountId == null) {
      return;
    }
    final current = await getIt<UserRepository>().getCurrentUser();
    if (current?.userId == accountId) {
      return;
    }
    final context = shellContext;
    if (context != null && context.mounted) {
      try {
        await context.read<UserBloc>().switchCurrentUser(accountId);
        return;
      } catch (_) {
        // 界面还没挂载 UserBloc 时直接用仓库切换。
      }
    }
    await getIt<UserRepository>().switchCurrentUser(accountId);
  }

  static Future<void> _goHome(GoRouter router) async {
    router.go(RoutePath.home);
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }

  static Future<void> _openNotices(GoRouter router, NoticeTab? tab) async {
    await _goHome(router);
    await router.push(
      RoutePath.notices,
      extra: <String, Object>{if (tab != null) 'initialTab': tab},
    );
  }

  static Future<void> _openNovelUpdate(
    GoRouter router,
    Map<String, dynamic> event,
  ) async {
    final novelId = (event['novelId'] as num?)?.toInt() ?? 0;
    final chapterId = (event['chapterId'] as num?)?.toInt() ?? 0;
    if (novelId > 0 && chapterId > 0) {
      await router.push(
        RoutePath.reader,
        extra: <String, Object>{
          'novelId': novelId,
          'chapterId': chapterId,
        },
      );
      return;
    }
    if (chapterId > 0) {
      int? resolved;
      try {
        resolved = await getIt<MasiroRepository>()
            .resolveNovelIdForChapter(chapterId);
      } catch (_) {
        resolved = null;
      }
      if (resolved != null && resolved > 0) {
        await router.push(
          RoutePath.reader,
          extra: <String, Object>{
            'novelId': resolved,
            'chapterId': chapterId,
          },
        );
        return;
      }
    }
    if (novelId > 0) {
      await router.push(
        RoutePath.novel,
        extra: <String, Object>{'novelId': novelId},
      );
      return;
    }
    if (!await _openUrl(router, event['targetUrl'], event['title'])) {
      await _openNotices(router, NoticeTab.novelUpdate);
    }
  }

  static Future<void> _openSystem(
    GoRouter router,
    Map<String, dynamic> event,
  ) async {
    if (!await _openUrl(router, event['targetUrl'], event['title'])) {
      await _openNotices(router, NoticeTab.system);
    }
  }

  static Future<void> _openReply(
    GoRouter router,
    Map<String, dynamic> event,
  ) async {
    final noticeId = int.tryParse('${event['noticeId'] ?? ''}');
    NoticeMiddleInfo? info;
    if (noticeId != null && noticeId > 0) {
      try {
        info = await getIt<MasiroRepository>().getNoticeMiddleInfo(noticeId);
      } catch (_) {
        info = null;
      }
    }
    if (info == null || info.url.isEmpty) {
      final target = _absoluteUri(event['targetUrl']);
      if (target != null && target.path == '/admin/novelView') {
        final novelId = int.tryParse(target.queryParameters['novel_id'] ?? '');
        if (novelId != null && novelId > 0) {
          info = NoticeMiddleInfo(
            url: target.toString(),
            type: 1,
            novelId: novelId,
            chapterId: 0,
            postId: 0,
          );
        }
      } else if (target != null && target.path == '/admin/novelReading') {
        final chapterId = int.tryParse(target.queryParameters['cid'] ?? '');
        if (chapterId != null && chapterId > 0) {
          info = NoticeMiddleInfo(
            url: target.toString(),
            type: 2,
            novelId: 0,
            chapterId: chapterId,
            postId: 0,
          );
        }
      }
    }
    if (info != null && info.url.isNotEmpty) {
      final uri = _absoluteUri(info.url);
      if (uri != null) {
        if (uri.path == '/admin/novelView' && info.novelId > 0) {
          await router.push(
            RoutePath.comments,
            extra: <String, dynamic>{
              'novelId': info.novelId,
              'targetCommentId': info.commentId,
              'topCommentId': info.topCommentId,
            },
          );
          return;
        }
        if (uri.path == '/admin/novelReading' && info.chapterId > 0) {
          await router.push(
            RoutePath.comments,
            extra: <String, dynamic>{
              'chapterId': info.chapterId,
              'targetCommentId': info.commentId,
              'topCommentId': info.topCommentId,
            },
          );
          return;
        }
        if (await _openUrl(router, info.url, event['title'])) {
          return;
        }
      }
    }
    if (await _openUrl(router, event['targetUrl'], event['title'])) {
      return;
    }
    await _openNotices(router, NoticeTab.reply);
  }

  static Future<bool> _openUrl(
    GoRouter router,
    Object? rawUrl,
    Object? title,
  ) async {
    final uri = _absoluteUri(rawUrl);
    if (uri == null) {
      return false;
    }
    final target = masiroLinkTargetFromUrl(uri.toString());
    if (target != null) {
      if (target.location == RoutePath.home) {
        router.go(target.location);
      } else {
        await router.push(target.location, extra: target.extra);
      }
      return true;
    }
    await router.push(
      RoutePath.webView,
      extra: <String, Object>{
        'url': uri.toString(),
        'title': title == null ? '' : '$title',
      },
    );
    return true;
  }

  static Uri? _absoluteUri(Object? rawUrl) {
    final target = '${rawUrl ?? ''}'.trim();
    if (target.isEmpty) {
      return null;
    }
    final value = target.startsWith('http')
        ? target
        : 'https://masiro.me/${target.replaceFirst(RegExp(r'^/+'), '')}';
    return Uri.tryParse(value);
  }
}

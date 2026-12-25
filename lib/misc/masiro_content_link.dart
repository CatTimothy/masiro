import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/web_link.dart';

/// 打开帖子和评论正文里的图片：复用详情页/阅读页的全屏看图。
void openMasiroHtmlImage(BuildContext context, ImageMetadata metadata) {
  ImageSource? best;
  for (final source in metadata.sources) {
    final url = source.url.trim();
    if (url.isEmpty) {
      continue;
    }
    if (best == null) {
      best = source;
      continue;
    }
    final bestArea = (best.width ?? 0) * (best.height ?? 0);
    final area = (source.width ?? 0) * (source.height ?? 0);
    if (area > bestArea) {
      best = source;
    }
  }
  final raw = best?.url.trim();
  if (raw == null || raw.isEmpty) {
    return;
  }
  final url = absoluteMasiroUrl(raw);
  if (context.mounted) {
    context.push(
      RoutePath.imageViewer,
      extra: {'url': url},
    );
  }
}

/// 打开公告/论坛/帖子正文里的链接。
///
/// 真白萌站内链接不再跟「链接打开方式」跳到系统浏览器：公告、论坛、帖子、
/// 小说分别进入原生页面，其余站内页用应用内 WebView。外部链接才跟随设置。
Future<bool> openMasiroContentLink(BuildContext context, String raw) async {
  final url = raw.trim();
  if (url.isEmpty) {
    return false;
  }
  final absolute = absoluteMasiroUrl(url);
  final announcementId = announcementIdFromUrl(absolute);
  if (announcementId != null && context.mounted) {
    await context.push(
      RoutePath.announcement,
      extra: {'announcementId': announcementId},
    );
    return true;
  }
  if (isAnnouncementListUrl(absolute) && context.mounted) {
    await context.push(RoutePath.announcements);
    return true;
  }
  final forumId = forumIdFromUrl(absolute);
  if (forumId != null && context.mounted) {
    await context.push(
      RoutePath.forumDetail,
      extra: {'forumId': forumId},
    );
    return true;
  }
  final postId = postIdFromUrl(absolute);
  if (postId != null && context.mounted) {
    await context.push(
      RoutePath.forumPost,
      extra: {'postId': postId},
    );
    return true;
  }
  final novelId = novelIdFromUrl(absolute);
  if (novelId != null && context.mounted) {
    await context.push(
      RoutePath.novel,
      extra: {'novelId': novelId},
    );
    return true;
  }
  final chapterId = chapterIdFromUrl(absolute);
  if (chapterId != null && context.mounted) {
    var chapterNovelId = int.tryParse(
      Uri.tryParse(absolute)?.queryParameters['novel_id'] ?? '',
    );
    if (chapterNovelId == null || chapterNovelId <= 0) {
      if (getIt.isRegistered<MasiroRepository>()) {
        try {
          chapterNovelId = await getIt<MasiroRepository>()
              .resolveNovelIdForChapter(chapterId);
        } catch (_) {
          chapterNovelId = null;
        }
      }
    }
    if (!context.mounted) {
      return false;
    }
    if (chapterNovelId != null && chapterNovelId > 0) {
      await context.push(
        RoutePath.reader,
        extra: {
          'novelId': chapterNovelId,
          'chapterId': chapterId,
        },
      );
      return true;
    }
    // 反查失败时退回站内 WebView，至少让付费章节页面能打开。
    await context.push(
      RoutePath.webView,
      extra: {'url': absolute},
    );
    return true;
  }
  if (isMasiroInternalUrl(absolute)) {
    if (context.mounted) {
      await context.push(RoutePath.webView, extra: {'url': absolute});
    }
    return true;
  }
  if (context.mounted) {
    await openWebLink(context, absolute);
  }
  return true;
}

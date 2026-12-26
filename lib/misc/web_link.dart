import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/router.dart';
import 'package:url_launcher/url_launcher.dart';

/// 正文/简介里可识别的 http(s) 链接。
final RegExp webLinkPattern = RegExp(r'https?://[^\s，。；、）】」』：？！“”‘’]+');

/// 按设置决定链接用系统浏览器还是应用内 WebView 打开。
///
/// 默认从外部浏览器打开；设置「链接用应用内打开」打开后直接进入应用内页，
/// 外部打开失败时也会回落到应用内页。
Future<void> openWebLink(BuildContext context, String url) async {
  if (supportsInAppWebView && PreferencesRepository().briefLinkInApp) {
    if (!context.mounted) {
      return;
    }
    await context.push(
      RoutePath.webView,
      extra: {'url': url, 'title': url},
    );
    return;
  }
  try {
    final opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && context.mounted) {
      await context.push(
        RoutePath.webView,
        extra: {'url': url, 'title': url},
      );
    }
  } catch (_) {
    if (!context.mounted) {
      return;
    }
    await context.push(
      RoutePath.webView,
      extra: {'url': url, 'title': url},
    );
  }
}

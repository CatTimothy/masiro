import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/history_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/context.dart';
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

/// 通用网页查看页：用于公告详情、推荐内容等站内页面。
class WebViewScreen extends StatefulWidget {
  const WebViewScreen({
    super.key,
    required this.url,
    this.title,
    this.scriptAfterLoad,
    this.popAfterScript = false,
    this.javascriptChannelName,
    this.interceptNavigation,
  });

  final String url;
  final String? title;

  /// 页面加载完成后执行的 JS（用于站内点赞 / 打赏这类 AJAX 操作）。
  final String? scriptAfterLoad;

  /// 执行完 JS 后自动返回（点赞这类不需要用户停留的操作）。
  final bool popAfterScript;

  /// 网页里可以通过这个 channel 把调试信息/结果回传给 App（会写进日志）。
  final String? javascriptChannelName;

  /// 返回 true 时阻止 WebView 自己跳转，由调用方改开原生页面。
  final bool Function(String url)? interceptNavigation;

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..clearCache();
    // 网页里点「上传图片」时弹出系统文件选择器（仅 Android 的 WebView 支持）
    final platform = _controller.platform;
    if (platform is AndroidWebViewController) {
      platform.setOnShowFileSelector((params) async {
        final logger = getIt<Logger>();
        try {
          logger.i(
            'webview file chooser opened accept=${params.acceptTypes} '
            'multiple=${params.mode}',
          );
          final file = await openFile();
          if (file == null) {
            logger.i('webview file chooser cancelled');
            return const <String>[];
          }
          // 复制到 app 缓存目录，保证 WebView 的 FileProvider 能读到
          final dir = await getTemporaryDirectory();
          final name = file.path.split('/').last;
          final target = '${dir.path}/webview_upload_$name';
          await File(file.path).copy(target);
          logger.i('webview file chooser picked ${file.path} -> $target');
          return [target];
        } catch (error) {
          logger.i('webview file picker failed: $error');
          return const <String>[];
        }
      });
    } else {
      getIt<Logger>().i('webview file chooser unsupported on this platform');
    }
    final channelName = widget.javascriptChannelName;
    if (channelName != null && channelName.isNotEmpty) {
      _controller.addJavaScriptChannel(
        channelName,
        onMessageReceived: (message) {
          getIt<Logger>().i('webview-js: ${message.message}');
        },
      );
    }
    _controller
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            if (widget.interceptNavigation?.call(request.url) ?? false) {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onPageFinished: (url) async {
            await _recordPostHistory(url);
            final script = widget.scriptAfterLoad;
            if (script == null || script.isEmpty) {
              return;
            }
            await _controller.runJavaScript(script);
            if (widget.popAfterScript && mounted) {
              await Future<void>.delayed(const Duration(milliseconds: 800));
              if (mounted) {
                context.pop();
              }
            }
          },
        ),
      )
      // 站内页面（打赏/点赞）会用缓存页面，先清一次缓存再加载，
      // 否则页面上的点赞数/打赏数可能是旧的。
      ..loadRequest(
        Uri.parse(widget.url),
        headers: const {
          'Cache-Control': 'no-cache',
          'Pragma': 'no-cache',
        },
      );
  }

  Future<void> _recordPostHistory(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.path != '/admin/post') {
      return;
    }
    try {
      final user = await getIt<UserRepository>().getCurrentUser();
      var title = await _pageTitle();
      if (title.isEmpty) {
        title = widget.title?.trim() ?? '';
      }
      if (title.isEmpty && mounted) {
        title = context.localizations().historyKindPost;
      }
      await HistoryRepository().recordWebOpen(
        userId: user?.userId ?? defaultUserId,
        url: url,
        title: title,
      );
    } catch (error) {
      getIt<Logger>().w('record web open history failed: $error');
    }
  }

  Future<String> _pageTitle() async {
    try {
      final result =
          await _controller.runJavaScriptReturningResult('document.title');
      if (result is! String) {
        return '';
      }
      final text = result.trim();
      if (text.length >= 2 && text.startsWith('"') && text.endsWith('"')) {
        try {
          final decoded = jsonDecode(text);
          if (decoded is String) {
            return decoded.trim();
          }
        } catch (_) {
          // WebView 返回的不是严格 JSON 时按原文使用。
          return text;
        }
      }
      return text;
    } catch (error) {
      getIt<Logger>().w('webview title failed: $error');
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(widget.title ?? ''),
      ),
      body: WebViewWidget(controller: _controller),
    );
  }
}

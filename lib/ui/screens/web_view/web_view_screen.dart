import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/di/get_it.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// 通用网页查看页：用于公告详情、推荐内容等站内页面。
class WebViewScreen extends StatefulWidget {
  const WebViewScreen({
    super.key,
    required this.url,
    this.title,
    this.scriptAfterLoad,
    this.popAfterScript = false,
    this.javascriptChannelName,
  });

  final String url;
  final String? title;

  /// 页面加载完成后执行的 JS（用于站内点赞 / 打赏这类 AJAX 操作）。
  final String? scriptAfterLoad;

  /// 执行完 JS 后自动返回（点赞这类不需要用户停留的操作）。
  final bool popAfterScript;

  /// 网页里可以通过这个 channel 把调试信息/结果回传给 App（会写进日志）。
  final String? javascriptChannelName;

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted);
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
          onPageFinished: (_) async {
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
      ..loadRequest(Uri.parse(widget.url));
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

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/webview_cookies.dart';
import 'package:masiro/ui/widgets/keyboard_control.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// 登录后的请求被 Cloudflare 拦截时，让用户在真实浏览器环境里完成验证。
///
/// 通过后带着 `cf_clearance` 返回；没有拿到新凭证时返回空字符串；
/// 用户直接关闭时返回 null。
class CloudflareVerifyScreen extends StatefulWidget {
  const CloudflareVerifyScreen({
    super.key,
    required this.url,
    this.staleClearance,
  });

  final String url;

  /// 已经失效的凭证，用来判断 WebView 里的是不是新的。
  final String? staleClearance;

  @override
  State<CloudflareVerifyScreen> createState() => _CloudflareVerifyScreenState();
}

class _CloudflareVerifyScreenState extends State<CloudflareVerifyScreen> {
  static const _pollInterval = Duration(milliseconds: 500);

  /// 正常页面连续出现这么多次仍没有新凭证，才认定这次验证没有用。
  static const _maxPassedPolls = 4;

  late final Logger _logger;
  late final WebViewController _controller;
  Timer? _timer;
  bool _checking = false;
  bool _loading = true;
  bool _failed = false;
  int _passedPolls = 0;

  @override
  void initState() {
    super.initState();
    _logger = getIt<Logger>();
    // 不设置 UA：直连请求用的就是 WebView 的默认 UA，两边必须一致。
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) {
              setState(() => _loading = false);
            }
          },
          onWebResourceError: (error) {
            if (mounted && (error.isForMainFrame ?? false)) {
              setState(() {
                _loading = false;
                _failed = true;
              });
            }
          },
        ),
      );
    _load();
    _timer = Timer.periodic(_pollInterval, (_) => unawaited(_check()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _load() {
    _passedPolls = 0;
    unawaited(_controller.loadRequest(Uri.parse(widget.url)));
  }

  void _retry() {
    setState(() {
      _loading = true;
      _failed = false;
    });
    _load();
  }

  Future<void> _check() async {
    if (_checking || _loading || _failed) {
      return;
    }
    _checking = true;
    try {
      final state = await _controller.runJavaScriptReturningResult(
        _pageStateScript,
      );
      if (!state.toString().contains('passed')) {
        _passedPolls = 0;
        return;
      }
      final cookies = await readWebViewCookies(
        url: widget.url,
        runJavaScript: _controller.runJavaScriptReturningResult,
      );
      if (!mounted) {
        return;
      }
      for (final cookie in cookies) {
        if (cookie.name == 'cf_clearance' &&
            cookie.value.isNotEmpty &&
            cookie.value != widget.staleClearance) {
          _finish(cookie.value);
          return;
        }
      }
      if (++_passedPolls >= _maxPassedPolls) {
        _finish('');
      }
    } catch (error) {
      // 页面正在跳转时脚本会失败，下一轮继续检查。
      _logger.d('cloudflare verify check failed: $error');
    } finally {
      _checking = false;
    }
  }

  void _finish(String clearance) {
    _timer?.cancel();
    context.pop(clearance);
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: localizations.close,
          icon: const Icon(Icons.close_rounded),
          onPressed: () => context.pop(),
        ),
        title: Text(localizations.cloudflareVerifyTitle),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(localizations.cloudflareVerifyHint),
          ),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                KeyboardPassthrough(
                  child: WebViewWidget(controller: _controller),
                ),
                if (_loading) const Center(child: AppLoadingIndicator()),
                if (_failed)
                  ColoredBox(
                    color: Theme.of(context).colorScheme.surface,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(localizations.errorNetwork),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _retry,
                            child: Text(localizations.retry),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 只看验证页自己的标志。正常页面也可能内嵌 Turnstile iframe 或
/// `challenge-platform` 脚本，不能拿它们判断。
const _pageStateScript = r'''
(() => {
  if (document.readyState !== 'complete') {
    return 'loading';
  }
  const title = document.title || '';
  const challenge =
    typeof window._cf_chl_opt !== 'undefined' ||
    /Just a moment|Attention Required|请稍候|請稍候/.test(title);
  return challenge ? 'challenge' : 'passed';
})()
''';

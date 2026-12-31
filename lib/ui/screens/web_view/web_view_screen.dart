import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/network/cloudflare_challenge.dart';
import 'package:masiro/data/repository/history_repository.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/cookie.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/share.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/webview_cookies.dart';
import 'package:masiro/ui/widgets/keyboard_control.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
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
    this.recordHistory = true,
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

  /// 点赞/打赏这类工具页不进入打开记录。
  final bool recordHistory;

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> {
  late final WebViewController _controller;
  String? _loadedTitle;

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
    _controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            if (widget.interceptNavigation?.call(request.url) ?? false) {
              return NavigationDecision.prevent;
            }
            if (request.isMainFrame && _shouldOpenOutside(request.url)) {
              unawaited(_openOutside(request.url));
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onPageFinished: (url) async {
            unawaited(_keepClearance(url));
            await _recordPageHistory(url);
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
      );
    unawaited(_open());
  }

  Future<void> _open() async {
    await _shareSession();
    if (!mounted) {
      return;
    }
    // 站内页面（打赏/点赞）会用缓存页面，先清一次缓存再加载，
    // 否则页面上的点赞数/打赏数可能是旧的。
    await _controller.loadRequest(
      Uri.parse(widget.url),
      headers: const {
        'Cache-Control': 'no-cache',
        'Pragma': 'no-cache',
      },
    );
  }

  /// 站内页面沿用 App 的登录和 Cloudflare 凭证，不用在网页里再验证一次。
  ///
  /// 凭证与 UA 绑定：Android 的直连请求本来就用 WebView 的 UA；鸿蒙登录时
  /// 用的是手机版 Chrome 的 UA，这里要一致。
  Future<void> _shareSession() async {
    if (isDesktop || !isMasiroInternalUrl(widget.url)) {
      return;
    }
    try {
      if (isOhos) {
        await _controller.setUserAgent(mobileChromeUserAgent);
      }
      await setWebViewCookies(
        await getCookies(),
        origin: MasiroUrl.baseUrlWithoutSlash,
      );
    } catch (error) {
      // 同步失败时网页仍可打开，只是可能要重新验证。
      getIt<Logger>().w('webview share session failed: $error');
    }
  }

  /// 在网页里重新通过了验证：把新凭证存回 App，下次不用再验证。
  Future<void> _keepClearance(String url) async {
    if (!isAndroid || !isMasiroInternalUrl(url)) {
      return;
    }
    try {
      String? clearanceOf(List<Cookie> cookies) => cookies
          .where((cookie) => cookie.name == cloudflareClearanceName)
          .map((cookie) => cookie.value)
          .where((value) => value.isNotEmpty)
          .lastOrNull;
      final current = clearanceOf(await getCookies());
      final fresh = clearanceOf(
        [
          for (final cookie in await readWebViewCookies(
            url: MasiroUrl.baseUrl,
            runJavaScript: _controller.runJavaScriptReturningResult,
          ))
            if (cookie.value != current) cookie,
        ],
      );
      if (fresh != null) {
        await storeCloudflareClearance(fresh);
      }
    } catch (error) {
      getIt<Logger>().w('webview keep clearance failed: $error');
    }
  }

  /// 站内页里点到外部网站时交给系统浏览器；开了「链接用应用内打开」则留在本页。
  bool _shouldOpenOutside(String url) {
    final scheme = Uri.tryParse(url)?.scheme;
    return (scheme == 'http' || scheme == 'https') &&
        isMasiroInternalUrl(widget.url) &&
        !isMasiroInternalUrl(url) &&
        !PreferencesRepository().briefLinkInApp;
  }

  Future<void> _openOutside(String url) async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (error) {
      getIt<Logger>().w('webview open external failed: $error');
    }
    if (!opened && mounted) {
      // loadRequest 不会再触发 onNavigationRequest，可以安全地留在本页打开。
      await _controller.loadRequest(Uri.parse(url));
    }
  }

  /// 分享当前网页：手机走系统分享，其余平台复制链接。
  Future<void> _share() async {
    final url = await _controller.currentUrl() ?? widget.url;
    final title = (_loadedTitle ?? widget.title ?? '').trim();
    final text = title.isEmpty || title == url ? url : '$title $url';
    final shared = await trySystemShare(text);
    if (shared || !mounted) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) {
      context.localizations().copied.toast();
    }
  }

  Future<void> _recordPageHistory(String url) async {
    if (!widget.recordHistory) {
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri == null ||
        (uri.host != 'masiro.me' && !uri.host.endsWith('.masiro.me')) ||
        uri.path.startsWith('/admin/auth/')) {
      return;
    }
    try {
      final user = await getIt<UserRepository>().getCurrentUser();
      final actualTitle = _cleanPageTitle(await _pageTitle());
      if (actualTitle.isNotEmpty && mounted && actualTitle != _loadedTitle) {
        setState(() => _loadedTitle = actualTitle);
      }
      var title = actualTitle;
      if (title.isEmpty) {
        title = widget.title?.trim() ?? '';
      }
      if (title.isEmpty && mounted) {
        title = context.localizations().historyKindWeb;
      }
      final image = await _pageImage();
      final resolvedImage = image.isEmpty ? '' : uri.resolve(image).toString();
      await HistoryRepository().recordWebOpen(
        userId: user?.userId ?? defaultUserId,
        url: url,
        title: title,
        coverUrl: resolvedImage,
      );
    } catch (error) {
      getIt<Logger>().w('record web open history failed: $error');
    }
  }

  Future<String> _pageTitle() async {
    try {
      final result =
          await _controller.runJavaScriptReturningResult('document.title');
      return _decodeJsString(result);
    } catch (error) {
      getIt<Logger>().w('webview title failed: $error');
      return '';
    }
  }

  Future<String> _pageImage() async {
    try {
      final result = await _controller.runJavaScriptReturningResult(r'''
(() => {
  const meta = document.querySelector('meta[property="og:image"]');
  if (meta && meta.content) return meta.content;
  const img = document.querySelector('.novel-cover img, .book-cover img, .cover img');
  return img && img.src ? img.src : '';
})()
''');
      return _decodeJsString(result);
    } catch (error) {
      getIt<Logger>().w('webview cover failed: $error');
      return '';
    }
  }

  String _decodeJsString(dynamic result) {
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
  }

  String _cleanPageTitle(String title) {
    final cleaned = title
        .trim()
        .replaceFirst(
          RegExp(
            r'\s*[-|｜–—]\s*(真白萌|Masiro).*$',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
    return cleaned;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(_loadedTitle ?? widget.title ?? ''),
        actions: [
          IconButton(
            tooltip: context.localizations().share,
            onPressed: _share,
            icon: const Icon(Icons.share_rounded),
          ),
        ],
      ),
      body: KeyboardPassthrough(
        child: WebViewWidget(controller: _controller),
      ),
    );
  }
}

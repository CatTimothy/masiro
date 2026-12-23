import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/database/dao/user_dao.dart';
import 'package:masiro/data/network/home_sections_parser.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/cookie.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/webview_cookies.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// 首页三个板块的手机浏览器同源抓取器。
///
/// 不直接解析 Dio 下载的静态 HTML，而是在一个已挂载、不可见的 WebView 里
/// 用当前账号打开 /admin，等页面执行完后按可见 DOM 提取推荐/公告/论坛条目。
/// 这样站点通过 UA、JavaScript 或响应式模块显示的差异不会影响解析。
class HomeSectionsWebView {
  HomeSectionsWebView._();

  static final HomeSectionsWebView instance = HomeSectionsWebView._();

  final ValueNotifier<WebViewController?> _controllerNotifier =
      ValueNotifier<WebViewController?>(null);
  WebViewController? _controller;
  Completer<void>? _hostReady;
  Future<void> _tail = Future<void>.value();

  /// 放在 MaterialApp.builder 的子树里。控制器创建后才挂载 WebView。
  Widget buildHost(BuildContext context) {
    return ValueListenableBuilder<WebViewController?>(
      valueListenable: _controllerNotifier,
      builder: (context, controller, _) {
        if (controller == null) {
          return const SizedBox.shrink();
        }
        return _HomeSectionsWebViewHost(
          key: ValueKey<WebViewController>(controller),
          controller: controller,
          onReady: _onHostReady,
        );
      },
    );
  }

  void _onHostReady() {
    final ready = _hostReady;
    if (ready != null && !ready.isCompleted) {
      ready.complete();
    }
  }

  Future<WebViewController> _ensureController() async {
    final existing = _controller;
    if (existing != null) {
      return existing;
    }
    final controller = WebViewController();
    await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    if (isOhos) {
      // 鸿蒙登录页也用这个 UA；沿用同一 UA 让 cf_clearance 会话保持一致。
      await controller.setUserAgent(mobileChromeUserAgent);
    }
    final ready = Completer<void>();
    _hostReady = ready;
    _controller = controller;
    _controllerNotifier.value = controller;
    try {
      await ready.future.timeout(const Duration(seconds: 3));
    } catch (_) {
      // 宿主未就绪时仍尝试加载；失败会回退到静态解析。
    }
    await WidgetsBinding.instance.endOfFrame;
    return controller;
  }

  Future<bool> _isCurrentAccount(int accountId) async {
    try {
      final current = await getIt<UserDao>().getCurrentUser();
      return current?.userId == accountId;
    } catch (_) {
      return false;
    }
  }

  /// 按顺序抓取一次首页三个板块；任何平台异常都返回 null，由调用方回退
  /// 到静态 HTML，不影响首页其他数据加载。
  Future<HomeSections?> fetch({required int accountId}) {
    final result = _tail.then((_) => _fetch(accountId));
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<HomeSections?> _fetch(int accountId) async {
    if (isDesktop || accountId <= 0) {
      return null;
    }
    if (!await _isCurrentAccount(accountId)) {
      return null;
    }
    try {
      final controller = await _ensureController();
      final cookies = await getCookies();
      if (cookies.isEmpty) {
        return null;
      }
      await clearWebViewCookiesForLogin();
      await setWebViewCookies(cookies, origin: MasiroUrl.baseUrlWithoutSlash);
      try {
        await controller.clearCache();
      } catch (_) {
        // 缓存清理失败不应阻断页面加载。
      }

      final finished = Completer<void>();
      var failed = false;
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (url) {
            if (!finished.isCompleted) {
              finished.complete();
            }
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame ?? false) {
              failed = true;
              if (!finished.isCompleted) {
                finished.complete();
              }
            }
          },
        ),
      );
      await controller.loadRequest(
        Uri.parse(MasiroUrl.adminUrl),
        headers: const <String, String>{
          'Cache-Control': 'no-cache',
          'Pragma': 'no-cache',
        },
      );
      try {
        await finished.future.timeout(const Duration(seconds: 7));
      } catch (_) {
        _log('home page load timeout');
        return null;
      }
      if (failed) {
        _log('home page load failed');
        return null;
      }
      if (!await _isCurrentAccount(accountId)) {
        return null;
      }

      final sections = await _extractStable(controller);
      if (!await _isCurrentAccount(accountId)) {
        return null;
      }
      if (sections != null) {
        _log(
          'home sections from webview: '
          'announcements=${sections.announcements.length} '
          'recommendations=${sections.recommendations.length} '
          'forums=${sections.forums.length} '
          'titles=${sections.recommendations.map((e) => e.title).join("|")}',
        );
      }
      return sections;
    } catch (error) {
      _log('home webview failed: $error');
      return null;
    }
  }

  Future<HomeSections?> _extractStable(WebViewController controller) async {
    HomeSections? last;
    String? previous;
    var stable = 0;
    for (var attempt = 0; attempt < 8; attempt++) {
      final current = await _extract(controller);
      if (current != null) {
        last = current;
        final signature = jsonEncode(<String, Object>{
          'announcements': current.announcements
              .map((item) => '${item.title}\u0000${item.url}')
              .toList(),
          'recommendations': current.recommendations
              .map((item) => '${item.title}\u0000${item.url}\u0000${item.brief}')
              .toList(),
          'forums': current.forums
              .map((item) => '${item.title}\u0000${item.url}\u0000${item.brief}')
              .toList(),
        });
        if (signature == previous) {
          stable++;
        } else {
          stable = 0;
        }
        previous = signature;
        // 三个板块都出现且连续两次提取一致，说明页面内容已经稳定。
        if (stable >= 1 &&
            current.recommendations.isNotEmpty &&
            current.announcements.isNotEmpty &&
            current.forums.isNotEmpty) {
          return current;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    return last;
  }

  Future<HomeSections?> _extract(WebViewController controller) async {
    final raw = await controller.runJavaScriptReturningResult(_extractScript);
    final text = _decodeJsString(raw);
    if (text == null || text.isEmpty) {
      return null;
    }
    final decoded = jsonDecode(text);
    if (decoded is! Map) {
      return null;
    }
    final announcements = <Announcement>[];
    for (final value in (decoded['announcements'] as List? ?? const [])) {
      if (value is! Map) {
        continue;
      }
      final title = _text(value['title']);
      final url = _relativeUrl(_text(value['url']));
      if (title.isEmpty || url.isEmpty) {
        continue;
      }
      announcements.add(Announcement(title: title, url: url));
    }
    final recommendations = <RecommendedItem>[];
    for (final value in (decoded['recommendations'] as List? ?? const [])) {
      if (value is! Map) {
        continue;
      }
      final title = _text(value['title']);
      final url = _relativeUrl(_text(value['url']));
      if (title.isEmpty || url.isEmpty) {
        continue;
      }
      recommendations.add(
        RecommendedItem(
          title: title,
          brief: _text(value['brief']),
          url: url,
        ),
      );
    }
    final forums = <RecommendedItem>[];
    for (final value in (decoded['forums'] as List? ?? const [])) {
      if (value is! Map) {
        continue;
      }
      final title = _text(value['title']);
      final url = _relativeUrl(_text(value['url']));
      if (title.isEmpty || url.isEmpty) {
        continue;
      }
      forums.add(
        RecommendedItem(
          title: title,
          brief: _text(value['brief']),
          url: url,
        ),
      );
    }
    if (announcements.isEmpty && recommendations.isEmpty && forums.isEmpty) {
      return null;
    }
    return HomeSections(
      announcements: announcements,
      recommendations: recommendations,
      forums: forums,
    );
  }

  void _log(String message) {
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().i('[home webview] $message');
    }
  }

}

String _text(Object? value) =>
    (value?.toString() ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();

String _relativeUrl(String value) {
  if (!value.startsWith('http')) {
    return value;
  }
  final uri = Uri.tryParse(value);
  if (uri == null) {
    return value;
  }
  final query = uri.hasQuery ? '?${uri.query}' : '';
  return '${uri.path}$query';
}

String? _decodeJsString(Object? raw) {
  if (raw == null) {
    return null;
  }
  final text = raw.toString();
  if (text.length >= 2 && text.startsWith('"') && text.endsWith('"')) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is String) {
        return decoded;
      }
    } catch (_) {
      // 不是 JSON 字符串时按原样处理。
    }
  }
  return text;
}

const String _extractScript = r'''
(function () {
  function norm(value) {
    return (value || '').replace(/\s+/g, ' ').trim();
  }
  function visible(el) {
    if (!el || !el.getBoundingClientRect) return false;
    var style = window.getComputedStyle(el);
    if (!style || style.display === 'none' || style.visibility === 'hidden' ||
        Number(style.opacity || '1') === 0) return false;
    var rect = el.getBoundingClientRect();
    return rect.width > 0 && rect.height > 0;
  }
  function hrefOf(a) {
    var href = a.getAttribute('href') || '';
    if (/^https?:\/\//i.test(href)) {
      try {
        var u = new URL(href);
        href = u.pathname + u.search;
      } catch (e) {
        return '';
      }
    }
    return href;
  }
  function dataOf(a) {
    var titleEl = a.querySelector('.rec-title') || a.querySelector('[class*="rec-title"]');
    var title = norm(titleEl ? titleEl.innerText : a.innerText);
    if (!title) return null;
    var briefEl = a.querySelector('.rec-brief') || a.querySelector('[class*="rec-brief"]');
    var brief = norm(briefEl ? briefEl.innerText : '');
    return { title: title, brief: brief, url: hrefOf(a) };
  }
  function unique(list) {
    var seen = {};
    var out = [];
    for (var i = 0; i < list.length; i++) {
      var item = list[i];
      if (!item || !item.url || seen[item.url]) continue;
      seen[item.url] = true;
      out.push(item);
    }
    return out;
  }
  function anchorsIn(root, tester) {
    var list = [];
    var anchors = root.querySelectorAll('a[href]');
    for (var i = 0; i < anchors.length; i++) {
      var a = anchors[i];
      if (!visible(a)) continue;
      var href = hrefOf(a);
      if (!tester(href)) continue;
      var data = dataOf(a);
      if (data) list.push(data);
    }
    return unique(list);
  }
  function findMore(part) {
    var anchors = document.querySelectorAll('a[href]');
    for (var i = 0; i < anchors.length; i++) {
      var a = anchors[i];
      if (!visible(a)) continue;
      if (hrefOf(a).indexOf(part) === -1) continue;
      if (norm(a.innerText).indexOf('查看更多') !== -1) return a;
    }
    return null;
  }
  function sectionByHeading(heading, tester, morePart) {
    var best = null;
    var bestScore = 0;
    var elements = document.querySelectorAll(
      'h1,h2,h3,h4,h5,h6,.card-head,.card-title,.section-title,.title,div,span');
    for (var i = 0; i < elements.length; i++) {
      var el = elements[i];
      if (!visible(el)) continue;
      if (norm(el.innerText) !== heading) continue;
      var node = el.parentElement;
      for (var depth = 0; depth < 8 && node; depth++, node = node.parentElement) {
        var items = anchorsIn(node, tester);
        if (items.length > 0) {
          var more = morePart ? node.querySelector('a[href*="' + morePart + '"]') : null;
          var score = items.length + (more && visible(more) ? 100 : 0);
          if (score > bestScore) {
            best = items;
            bestScore = score;
          }
          break;
        }
      }
    }
    return best;
  }
  function sectionByMore(part, tester, heading) {
    var more = findMore(part);
    if (more) {
      var node = more.parentElement;
      for (var depth = 0; depth < 8 && node; depth++, node = node.parentElement) {
        var items = anchorsIn(node, tester);
        if (items.length > 0) return items;
      }
    }
    return sectionByHeading(heading, tester, part);
  }
  function isNovel(href) {
    return href.indexOf('/admin/novelView?') !== -1;
  }
  function isForum(href) {
    return href.indexOf('/admin/forum?') !== -1;
  }
  function isAnnouncement(href) {
    return href.indexOf('/admin/announcementPage?') !== -1;
  }
  var announcements = [];
  var announcementAnchors = document.querySelectorAll('a[href]');
  for (var i = 0; i < announcementAnchors.length; i++) {
    var anchor = announcementAnchors[i];
    if (!visible(anchor)) continue;
    var href = hrefOf(anchor);
    if (!isAnnouncement(href)) continue;
    var span = anchor.querySelector('span');
    var title = norm(span ? span.innerText : anchor.innerText);
    if (!title) continue;
    announcements.push({ title: title, url: href });
  }
  var recommendations = sectionByMore(
    '/admin/novels', function (href) { return isNovel(href) || isForum(href); }, '小说推荐');
  var forums = sectionByMore(
    '/admin/forumList?type=2', isForum, '论坛推荐');
  return JSON.stringify({
    url: location.href,
    title: document.title,
    announcements: unique(announcements),
    recommendations: recommendations || [],
    forums: forums || []
  });
})()
''';

class _HomeSectionsWebViewHost extends StatefulWidget {
  const _HomeSectionsWebViewHost({
    super.key,
    required this.controller,
    required this.onReady,
  });

  final WebViewController controller;
  final VoidCallback onReady;

  @override
  State<_HomeSectionsWebViewHost> createState() =>
      _HomeSectionsWebViewHostState();
}

class _HomeSectionsWebViewHostState extends State<_HomeSectionsWebViewHost> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        Future<void>.delayed(const Duration(milliseconds: 350), () {
          if (mounted) {
            widget.onReady();
          }
        }),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Offstage(
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: WebViewWidget(controller: widget.controller),
      ),
    );
  }
}

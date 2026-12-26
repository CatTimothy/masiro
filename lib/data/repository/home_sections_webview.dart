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
  Future<HomeSections?>? _inFlight;
  int? _inFlightAccountId;
  int _fetchToken = 0;
  int? _webviewAccountId;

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
    final inFlight = _inFlight;
    if (inFlight != null && _inFlightAccountId == accountId) {
      // 同一账号连续刷新时共享正在进行的抓取，避免 WebView 加载排队。
      return inFlight;
    }
    final token = ++_fetchToken;
    final result = _tail.then((_) => _fetch(accountId));
    _tail = result.then<void>((_) {}, onError: (_) {});
    final wrapped = result.whenComplete(() {
      if (_fetchToken == token) {
        _inFlight = null;
        _inFlightAccountId = null;
      }
    });
    _inFlight = wrapped;
    _inFlightAccountId = accountId;
    return wrapped;
  }

  /// 调试：导出当前账号 `/admin` 的真实 WebView DOM 和定位诊断信息。
  Future<String?> dumpDom({required int accountId}) {
    final result = _tail.then((_) => _dumpDom(accountId));
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<WebViewController?> _prepareAdmin(int accountId) async {
    if (isDesktop || accountId <= 0) {
      return null;
    }
    if (!await _isCurrentAccount(accountId)) {
      return null;
    }
    final controller = await _ensureController();
    final cookies = await getCookies();
    if (cookies.isEmpty) {
      return null;
    }
    if (_webviewAccountId != accountId) {
      // 切号或首次使用时才清 WebView Cookie/缓存，避免同账号每次刷新都
      // 清空会话并重新下载整页资源（鸿蒙首页变慢/偶发超时的主要来源）。
      await clearWebViewCookiesForLogin();
      try {
        await controller.clearCache();
      } catch (_) {
        // 缓存清理失败不应阻断页面加载。
      }
      _webviewAccountId = accountId;
    }
    await setWebViewCookies(cookies, origin: MasiroUrl.baseUrlWithoutSlash);
    return controller;
  }

  Future<void> _openAdmin(WebViewController controller) async {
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
      await finished.future.timeout(const Duration(seconds: 15));
    } catch (_) {
      _log('home page load timeout');
      rethrow;
    }
    if (failed) {
      _log('home page load failed');
      throw StateError('home page load failed');
    }
  }

  Future<HomeSections?> _fetch(int accountId) async {
    try {
      final controller = await _prepareAdmin(accountId);
      if (controller == null) {
        return null;
      }
      await _openAdmin(controller);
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
          'banners=${sections.banners.length} '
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

  Future<String?> _dumpDom(int accountId) async {
    try {
      final controller = await _prepareAdmin(accountId);
      if (controller == null) {
        return null;
      }
      await _openAdmin(controller);
      if (!await _isCurrentAccount(accountId)) {
        return null;
      }
      // 页面加载完成后再给前端脚本一点渲染/懒加载时间。
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      if (!await _isCurrentAccount(accountId)) {
        return null;
      }
      final raw = await controller.runJavaScriptReturningResult(_domScript);
      final text = _decodeJsString(raw);
      _log('home dom dump collected len=${text?.length ?? 0}');
      return text;
    } catch (error) {
      _log('home dom dump failed: $error');
      return null;
    }
  }

  Future<HomeSections?> _extractStable(WebViewController controller) async {
    HomeSections? last;
    String? previous;
    var stable = 0;
    for (var attempt = 0; attempt < 8; attempt++) {
      final current = await _extract(controller, logEmpty: attempt == 7);
      if (current != null) {
        last = current;
        final signature = jsonEncode(<String, Object>{
          'banners': current.banners
              .map(
                (item) =>
                    '${item.title}\u0000${item.url}\u0000'
                    '${item.imageUrl}\u0000${item.aspectRatio}',
              )
              .toList(),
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

  Future<HomeSections?> _extract(
    WebViewController controller, {
    bool logEmpty = false,
  }) async {
    final raw = await controller.runJavaScriptReturningResult(_extractScript);
    final text = _decodeJsString(raw);
    if (text == null || text.isEmpty) {
      return null;
    }
    final decoded = jsonDecode(text);
    if (decoded is! Map) {
      return null;
    }
    final banners = <HomeBanner>[];
    for (final value in (decoded['banners'] as List? ?? const [])) {
      if (value is! Map) {
        continue;
      }
      final imageUrl = _text(value['imageUrl']);
      if (imageUrl.isEmpty) {
        continue;
      }
      banners.add(
        HomeBanner(
          imageUrl: imageUrl,
          url: _bannerUrl(_text(value['url'])),
          title: _text(value['title']),
          aspectRatio: (value['aspectRatio'] as num?)?.toDouble() ?? 0,
        ),
      );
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
    if (logEmpty && (recommendations.isEmpty || forums.isEmpty)) {
      final debug = decoded['debug'];
      if (debug != null) {
        _log('home webview empty sections debug=${jsonEncode(debug)}');
      }
    }
    if (banners.isEmpty &&
        announcements.isEmpty &&
        recommendations.isEmpty &&
        forums.isEmpty) {
      return null;
    }
    return HomeSections(
      banners: banners,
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

String _bannerUrl(String value) {
  final raw = value.trim();
  if (raw.isEmpty) {
    return '';
  }
  if (raw.startsWith('http://') || raw.startsWith('https://')) {
    return raw;
  }
  if (raw.startsWith('//')) {
    return 'https:$raw';
  }
  return _relativeUrl(raw);
}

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
    if (!root) return [];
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
  function isMoreText(text) {
    return text.indexOf('查看更多') !== -1 ||
      text.indexOf('查看全部') !== -1;
  }
  function findMore(part) {
    var anchors = document.querySelectorAll('a[href]');
    for (var i = 0; i < anchors.length; i++) {
      var a = anchors[i];
      if (!visible(a)) continue;
      if (hrefOf(a).indexOf(part) === -1) continue;
      if (isMoreText(norm(a.innerText))) return a;
    }
    return null;
  }
  function sectionByIds(ids, tester) {
    var best = null;
    var bestScore = 0;
    for (var i = 0; i < ids.length; i++) {
      var el = document.getElementById(ids[i]);
      if (!el) continue;
      var items = anchorsIn(el, tester);
      if (items.length === 0) continue;
      var score = items.length * 10 + (visible(el) ? 1000 : 0);
      if (score > bestScore) {
        best = items;
        bestScore = score;
      }
    }
    return best;
  }
  function sectionByHeading(heading, tester, morePart) {
    var best = null;
    var bestScore = 0;
    var elements = document.querySelectorAll(
      'h1,h2,h3,h4,h5,h6,.card-head,.card-title,.section-title,.title,div,span');
    for (var i = 0; i < elements.length; i++) {
      var el = elements[i];
      if (!visible(el)) continue;
      var text = norm(el.innerText);
      if (text.indexOf(heading) === -1) continue;
      if (text.length > heading.length + 24) continue;
      var node = el.parentElement;
      for (var depth = 0; depth < 8 && node; depth++, node = node.parentElement) {
        var items = anchorsIn(node, tester);
        if (items.length > 0) {
          var more = morePart ? node.querySelector('a[href*="' + morePart + '"]') : null;
          var score = items.length * 10 + (more && visible(more) ? 1000 : 0) - depth;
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
  function sectionByClass(part, tester) {
    var best = null;
    var bestScore = 0;
    var nodes = document.querySelectorAll('[id*="' + part + '"], [class*="' + part + '"]');
    for (var i = 0; i < nodes.length; i++) {
      var el = nodes[i];
      if (!visible(el)) continue;
      var items = anchorsIn(el, tester);
      if (items.length === 0) continue;
      var score = items.length * 10;
      if (score > bestScore) {
        best = items;
        bestScore = score;
      }
    }
    return best;
  }
  function recAnchors(tester) {
    var list = [];
    var anchors = document.querySelectorAll('a[href]');
    for (var i = 0; i < anchors.length; i++) {
      var a = anchors[i];
      if (!visible(a)) continue;
      if (!a.querySelector('.rec-title') && !a.querySelector('[class*="rec-title"]')) continue;
      var href = hrefOf(a);
      if (!tester(href)) continue;
      var data = dataOf(a);
      if (data) list.push(data);
    }
    return unique(list);
  }
  function pick(list) {
    for (var i = 0; i < list.length; i++) {
      if (list[i] && list[i].length > 0) return list[i];
    }
    return [];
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
  function isRecLink(href) {
    return isNovel(href) || isForum(href);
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
  var recById = sectionByIds(['recommends'], isRecLink);
  var recByMore = sectionByMore('/admin/novels', isRecLink, '小说推荐');
  var recByHeading = sectionByHeading('小说推荐', isRecLink, '/admin/novels');
  var recByClass = sectionByClass('recommend', isRecLink);
  var recByTitle = recAnchors(isNovel);
  var recommendations = pick([recById, recByMore, recByHeading, recByClass, recByTitle]);
  var forumById = sectionByIds(['forums'], isForum);
  var forumByMore = sectionByMore('/admin/forumList?type=2', isForum, '论坛推荐');
  var forumByHeading = sectionByHeading('论坛推荐', isForum, '/admin/forumList?type=2');
  var forumByClass = sectionByClass('forum', isForum);
  var forumByTitle = recAnchors(isForum);
  var forums = pick([forumById, forumByMore, forumByHeading, forumByClass, forumByTitle]);
  function bannerHrefOf(el) {
    var a = el.tagName === 'A' ? el : el.querySelector('a[href]');
    if (!a) {
      var p = el.parentElement;
      for (var d = 0; d < 4 && p; d++, p = p.parentElement) {
        if (p.tagName === 'A' && p.getAttribute('href')) {
          a = p;
          break;
        }
      }
    }
    if (!a) return '';
    var raw = a.getAttribute('href') || '';
    if (!raw) return '';
    try {
      var base = new URL(location.href);
      if (base.pathname.endsWith('/admin')) {
        base.pathname += '/';
      }
      var u = new URL(raw, base);
      if (u.host === location.host) return u.pathname + u.search;
      return u.href;
    } catch (e) {
      return hrefOf(a);
    }
  }
  function bannerImageOf(img) {
    if (!img) return '';
    var src = img.getAttribute('data-src') ||
      img.getAttribute('data-original') ||
      img.getAttribute('data-lazy-src') ||
      img.currentSrc || img.src || '';
    if (!src) {
      var parent = img.parentElement;
      var bg = parent ? window.getComputedStyle(parent).backgroundImage : '';
      var match = (bg || '').match(/url\(["']?([^"')]+)["']?\)/i);
      if (match) src = match[1];
    }
    return src || '';
  }
  function uniqueBanners(list) {
    var seen = {};
    var out = [];
    for (var i = 0; i < list.length; i++) {
      var item = list[i];
      if (!item || !item.imageUrl) continue;
      var key = item.imageUrl + '|' + item.url;
      if (seen[key]) continue;
      seen[key] = true;
      out.push(item);
    }
    return out;
  }
  function extractBanners() {
    var nodes = document.querySelectorAll(
      '.swiper-container,.swiper,[class*="swiper-container"],[class*="banner"],[id*="banner"],[class*="carousel"]');
    var best = [];
    var bestScore = -1;
    for (var i = 0; i < nodes.length; i++) {
      var node = nodes[i];
      if (!visible(node)) continue;
      var slides = node.querySelectorAll('.swiper-slide');
      if (slides.length === 0) slides = node.querySelectorAll('img');
      var items = [];
      for (var j = 0; j < slides.length; j++) {
        var slide = slides[j];
        var img = slide.tagName === 'IMG' ? slide : slide.querySelector('img');
        if (!img) continue;
        var imageUrl = bannerImageOf(img);
        if (!imageUrl) continue;
        items.push({
          imageUrl: imageUrl,
          url: bannerHrefOf(slide),
          title: norm(img.getAttribute('alt') || '') || norm(img.parentElement ? img.parentElement.innerText : ''),
          aspectRatio: img.naturalWidth > 0 && img.naturalHeight > 0
            ? img.naturalWidth / img.naturalHeight : 0,
        });
      }
      items = uniqueBanners(items);
      if (items.length === 0) continue;
      var rect = node.getBoundingClientRect();
      var nodeRatio = rect.width > 0 && rect.height > 0
        ? rect.width / rect.height : 0;
      if (nodeRatio > 0) {
        for (var k = 0; k < items.length; k++) {
          items[k].aspectRatio = nodeRatio;
        }
      }
      var score = items.length * 10 - rect.top / 40;
      if (node.querySelector('.swiper-pagination,.swiper-pagination-bullets')) score += 1000;
      if (node.querySelector('.swiper-button-next,.swiper-button-prev')) score += 100;
      if (score > bestScore) {
        best = items;
        bestScore = score;
      }
    }
    return best;
  }
  var banners = extractBanners();
  var more = [];
  var moreAnchors = document.querySelectorAll('a[href]');
  for (var i = 0; i < moreAnchors.length; i++) {
    var a = moreAnchors[i];
    if (!visible(a)) continue;
    var mh = hrefOf(a);
    if (mh.indexOf('/admin/novels') === -1 &&
        mh.indexOf('/admin/forumList?type=2') === -1) continue;
    more.push({ href: mh, text: norm(a.innerText).substring(0, 60) });
  }
  return JSON.stringify({
    url: location.href,
    title: document.title,
    banners: banners,
    announcements: unique(announcements),
    recommendations: recommendations,
    forums: forums,
    debug: {
      rec: {
        byId: recById ? recById.length : 0,
        byMore: recByMore ? recByMore.length : 0,
        byHeading: recByHeading ? recByHeading.length : 0,
        byClass: recByClass ? recByClass.length : 0,
        byTitle: recByTitle ? recByTitle.length : 0,
      },
      forums: {
        byId: forumById ? forumById.length : 0,
        byMore: forumByMore ? forumByMore.length : 0,
        byHeading: forumByHeading ? forumByHeading.length : 0,
        byClass: forumByClass ? forumByClass.length : 0,
        byTitle: forumByTitle ? forumByTitle.length : 0,
      },
      more: more.slice(0, 20),
    },
  });
})()
''';

/// 调试：导出 WebView 里真实的 /admin DOM 和推荐区块定位信息。
/// 结果由 Dart 侧分片写进日志；输出前脱敏 token/password，不输出 Cookie。
const String _domScript = r'''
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
  function redact(text) {
    if (!text) return text;
    var safe = String(text);
    var tokenInputs = document.querySelectorAll('input[name="_token"]');
    for (var i = 0; i < tokenInputs.length; i++) {
      var value = tokenInputs[i].value;
      if (value && value.length > 8) {
        safe = safe.split(String(value)).join('***');
      }
    }
    safe = safe.replace(/(name="_token"[^>]*value=")[^"]*/gi, '$1***');
    safe = safe.replace(/(value=")[^"]*("[^>]*name="_token")/gi, '$1***$2');
    safe = safe.replace(/(_token=)[^&\s"'<>]*/gi, '$1***');
    safe = safe.replace(/(\"_token\"\s*:\s*\")[^\"]*/gi, '$1***');
    safe = safe.replace(/(\"csrf[^\"]*\"\s*:\s*\")[^\"]*/gi, '$1***');
    safe = safe.replace(/(password=)[^&\s]*/gi, '$1***');
    safe = safe.replace(/(\"password\"\s*:\s*\")[^\"]*/gi, '$1***');
    safe = safe.replace(/(name="password"[^>]*value=")[^"]*/gi, '$1***');
    safe = safe.replace(/(X-CSRF-TOKEN:\s*)[^\r\n]*/gi, '$1***');
    return safe;
  }
  function cls(value) {
    return String(value || '').substring(0, 120);
  }
  function parentOf(el) {
    var p = el && el.parentElement;
    return p ? (p.tagName + '.' + cls(p.className)) : '';
  }
  function anchorInfo(a) {
    return {
      visible: visible(a),
      href: hrefOf(a),
      text: norm(a.innerText).substring(0, 90),
      cls: cls(a.className),
      parent: parentOf(a),
    };
  }
  var linkPattern = /novelView|forum|announcementPage|novels|forumList/;
  var anchors = document.querySelectorAll('a[href]');
  var links = [];
  var more = [];
  for (var i = 0; i < anchors.length; i++) {
    var a = anchors[i];
    var href = hrefOf(a);
    if (linkPattern.test(href)) {
      links.push(anchorInfo(a));
    }
    var text = norm(a.innerText);
    if (text.indexOf('更多') !== -1 || text.indexOf('查看全部') !== -1 ||
        href.indexOf('/admin/novels') !== -1 ||
        href.indexOf('/admin/forumList?type=2') !== -1) {
      more.push(anchorInfo(a));
    }
  }
  var headings = [];
  var elements = document.querySelectorAll(
    'h1,h2,h3,h4,h5,h6,.card-head,.card-title,.section-title,.title,div,span');
  for (var i = 0; i < elements.length; i++) {
    var el = elements[i];
    var t = norm(el.innerText);
    if (!t || t.length > 36) continue;
    var idcls = (el.id || '') + ' ' + (el.className || '');
    if (t.indexOf('推荐') === -1 && t.indexOf('公告') === -1 &&
        t.indexOf('最新') === -1 && !/recommend|forum|announce/i.test(idcls)) continue;
    headings.push({
      visible: visible(el),
      tag: el.tagName,
      text: t,
      id: el.id || '',
      cls: cls(el.className),
      parent: parentOf(el),
    });
  }
  var containers = [];
  var selectors = [
    '#recommends', '#forums', '#recommend', '#forum',
    '[id*="recommend"]', '[class*="recommend"]',
    '[id*="forum"]', '[class*="forum"]',
  ];
  for (var s = 0; s < selectors.length; s++) {
    var nodes = document.querySelectorAll(selectors[s]);
    for (var n = 0; n < nodes.length; n++) {
      var node = nodes[n];
      if (!node || node === document.body || node === document.documentElement) continue;
      containers.push({
        selector: selectors[s],
        tag: node.tagName,
        id: node.id || '',
        cls: cls(node.className),
        visible: visible(node),
        anchors: node.querySelectorAll('a[href]').length,
        recTitles: node.querySelectorAll('[class*="rec-title"]').length,
        html: redact(node.outerHTML || '').substring(0, 2200),
      });
    }
  }
  var html = redact(document.documentElement.outerHTML || '');
  var fullHtml = html.length > 160000 ? html.substring(0, 160000) : html;
  var bodyText = norm(document.body ? document.body.innerText : '');
  return JSON.stringify({
    meta: {
      url: location.href,
      title: document.title,
      ua: navigator.userAgent,
      width: window.innerWidth,
      height: window.innerHeight,
      readyState: document.readyState,
      bodyTextLength: bodyText.length,
    },
    counts: {
      recTitle: document.querySelectorAll('[class*="rec-title"]').length,
      novelLinks: document.querySelectorAll('a[href*="/admin/novelView?"]').length,
      forumLinks: document.querySelectorAll('a[href*="/admin/forum?"]').length,
      announcementLinks: document.querySelectorAll('a[href*="/admin/announcementPage?"]').length,
      recommendsById: !!document.getElementById('recommends'),
      forumsById: !!document.getElementById('forums'),
    },
    headings: headings.slice(0, 80),
    more: more.slice(0, 60),
    links: links.slice(0, 250),
    containers: containers.slice(0, 40),
    htmlLen: html.length,
    html: fullHtml,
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

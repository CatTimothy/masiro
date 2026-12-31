import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:injectable/injectable.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/database/dao/user_dao.dart';
import 'package:masiro/data/network/announcement_parser.dart';
import 'package:masiro/data/network/chapter_page_parser.dart';
import 'package:masiro/data/network/forum_parser.dart';
import 'package:masiro/data/network/gacha_parser.dart';
import 'package:masiro/data/network/home_sections_parser.dart';
import 'package:masiro/data/network/masiro_api.dart';
import 'package:masiro/data/network/my_items_parser.dart';
import 'package:masiro/data/network/my_style_parser.dart';
import 'package:masiro/data/network/notice_center_parser.dart';
import 'package:masiro/data/network/novel_filter_parser.dart';
import 'package:masiro/data/network/post_collection_parser.dart';
import 'package:masiro/data/network/ranking_parser.dart';
import 'package:masiro/data/network/response/novel_detail_response.dart';
import 'package:masiro/data/network/response/paged_novel_response.dart';
import 'package:masiro/data/network/response/recent_updates_response.dart';
import 'package:masiro/data/network/site_form_parser.dart';
import 'package:masiro/data/network/site_table_parser.dart';
import 'package:masiro/data/repository/adapter/chapter_detail_response_adapter.dart';
import 'package:masiro/data/repository/adapter/comment_response_adapter.dart';
import 'package:masiro/data/repository/adapter/novel_detail_response_adapter.dart';
import 'package:masiro/data/repository/adapter/novel_response_adapter.dart';
import 'package:masiro/data/repository/adapter/profile_response_adapter.dart';
import 'package:masiro/data/repository/adapter/user_center_adapter.dart';
import 'package:masiro/data/repository/home_page_cache.dart';
import 'package:masiro/data/repository/home_sections_webview.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/comment.dart';
import 'package:masiro/data/repository/model/notice_center.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/data/repository/model/paged_data.dart';
import 'package:masiro/data/repository/model/profile.dart';
import 'package:masiro/data/repository/model/ranking_category.dart';
import 'package:masiro/data/repository/model/shop_kind.dart';
import 'package:masiro/data/repository/model/user_center.dart';
import 'package:masiro/data/repository/novel_detail_cache.dart';
import 'package:masiro/data/repository/novel_notice_store.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/site_form_cache.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/filter_form_dump.dart';
import 'package:masiro/misc/forum_comment_read.dart';
import 'package:masiro/misc/html_entities.dart';
import 'package:masiro/misc/offline_download.dart';
import 'package:masiro/misc/paging.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/site_user_agent.dart';
import 'package:masiro/misc/zh_conversion.dart';
// TODO(qixiao): Create error handlers or interceptors to globally handle errors.

@lazySingleton
class MasiroRepository {
  Map<int, UserCenterBadgeDefinition> _badgeDefinitions = const {};
  String? _badgeScriptUrl;
  final Map<int, int> _chapterNovelIds = <int, int>{};

  Future<List<Novel>> getFavorites({String? keyword, Dio? dio}) async {
    final allNovels = await collectAllPages((page) async {
      final response = await MasiroApi.getPagedNovelCollection(
        page: page,
        keyword: keyword,
        dio: dio,
      );
      if (page == 1) {
        _logNovelKeysOnce();
      }
      return (
        response.novels.map(novelResponseToNovel).toList(),
        response.pages,
      );
    });
    return _filterR17(allNovels);
  }

  /// 第一次拉到列表时把原始字段名写进日志，便于确认 r17 的真实字段。
  void _logNovelKeysOnce() {
    if (_novelKeysLogged) {
      return;
    }
    _novelKeysLogged = true;
    final keys = NovelResponse.lastRawKeys;
    if (keys != null) {
      getIt<Logger>().i(
        'novel json keys=${keys.join(',')} r17Raw=${NovelResponse.lastRawR17}',
      );
    }
  }

  static bool _novelKeysLogged = false;

  /// 设置里开启「屏蔽 R17」时把 R17 作品过滤掉。
  List<Novel> _filterR17(List<Novel> novels) {
    if (!PreferencesRepository().hideR17) {
      return novels;
    }
    final filtered = novels.where((novel) => !novel.r17).toList();
    return filtered;
  }

  /// 本机保存的详情；没有时返回 `null`。
  Future<CachedNovelDetail?> getCachedNovelDetail(int novelId) async =>
      NovelDetailCacheStore.instance.load(
        novelId,
        userId: await _currentUserIdOrDefault(),
      );

  /// 保存详情供断网时查看；失败只记日志，不影响当前页面。
  Future<void> saveNovelDetailLocally(int novelId, NovelDetail detail) async {
    try {
      await OfflineDownloadManager.instance.ensureLoaded();
      await NovelDetailCacheStore.instance.save(
        novelId,
        detail,
        userId: await _currentUserIdOrDefault(),
        keepIds: {
          for (final task in OfflineDownloadManager.instance.tasks)
            task.novelId,
        },
      );
    } catch (error) {
      getIt<Logger>().w('save novel detail failed: $error');
    }
  }

  Future<int> _currentUserIdOrDefault() async {
    try {
      final user = await getIt<UserRepository>().getCurrentUser();
      return user?.userId ?? defaultUserId;
    } catch (_) {
      // 读不到当前账号时按未登录处理。
      return defaultUserId;
    }
  }

  Future<NovelDetail> getNovelDetail(int novelId) async {
    final response = await MasiroApi.getNovelDetail(novelId);
    final detail = novelDetailResponseToNovelDetail(response);
    unawaited(saveNovelDetailLocally(novelId, detail));
    return detail;
  }

  Future<ChapterDetail> getChapterDetail(int novelId, int chapterId) async {
    final response = await MasiroApi.getChapterDetail(novelId, chapterId);
    return chapterDetailResponseToChapterDetail(response);
  }

  Future<void> addNovelToFavorites(int novelId, String csrfToken) async {
    await MasiroApi.collectNovel(novelId, csrfToken);
  }

  Future<void> removeNovelFromFavorites(int novelId, String csrfToken) async {
    await MasiroApi.uncollectNovel(novelId, csrfToken);
  }

  NovelFilterOptions? _filterOptionsCache;

  /// 拉取「所有小说」页并解析出筛选表单（状态 / 排序 / 标签）。
  ///
  /// 结果会缓存：站点表单很少变，没必要每次开面板都重新抓一次页面。
  Future<NovelFilterOptions> getFilterOptions({bool refresh = false}) async {
    final cached = _filterOptionsCache;
    if (cached != null && !refresh) {
      return cached;
    }
    final html = await MasiroApi.fetchNovelsPageHtml();
    final options = parseNovelFilterOptions(html);
    if (!options.isEmpty) {
      _filterOptionsCache = options;
    }
    return _filterOptionsCache ?? options;
  }

  /// 按标签名找站点筛选用的标签 id；找不到返回 null。
  Future<String?> findTagIdByName(String name) async {
    final target = name.trim();
    final options = await getFilterOptions();
    for (final tag in options.tags) {
      if (tag.name.trim() == target) {
        return tag.id;
      }
    }
    return null;
  }

  Future<PagedData<Novel>> searchNovels({
    String? keyword,
    int? page,
    bool? isOriginal,
    String? status,
    String? order,
    String? tags,
  }) async {
    final pageNumber = page ?? 1;
    final raw = keyword?.trim() ?? '';
    // 搜索同时查简体 / 繁体：先把关键词转出两种写法（去重），
    // 一次输入就能同时搜到「轮回」和「輪迴」。
    final variants = <String>{};
    if (raw.isEmpty) {
      variants.add('');
    } else {
      variants.add(raw);
      variants.add(ZhConversion.toSimplified(raw));
      variants.add(ZhConversion.toTraditional(raw));
    }

    final merged = <Novel>[];
    final seen = <int>{};
    var totalPages = 0;
    var totalCount = 0;
    String? responsePage;
    for (final variant in variants) {
      final response = await MasiroApi.searchNovels(
        page: pageNumber,
        keyword: variant.isEmpty ? keyword : variant,
        isOriginal: isOriginal,
        status: status,
        order: order,
        tags: tags,
      );
      _logNovelKeysOnce();
      for (final novel in response.novels.map(novelResponseToNovel)) {
        if (seen.add(novel.id)) {
          merged.add(novel);
        }
      }
      if (response.pages > totalPages) {
        totalPages = response.pages;
      }
      if (response.total > totalCount) {
        totalCount = response.total;
      }
      responsePage ??= response.page;
    }

    return PagedData<Novel>(
      data: _filterR17(merged),
      page: int.parse(responsePage ?? '$pageNumber'),
      totalCount: totalCount,
      totalPages: totalPages,
    );
  }

  Future<String> purchasePaidChapter({
    required int chapterId,
    required int cost,
    required int type,
    required String csrfToken,
  }) async {
    final response = await MasiroApi.pay(
      chapterId: chapterId,
      cost: cost,
      type: type,
      csrfToken: csrfToken,
    );
    return response.code == 1 ? response.msg : throw Exception(response.msg);
  }

  RecentUpdatesResponse? _recentUpdatesCache;
  DateTime? _recentUpdatesAt;
  int? _homeAccountId;
  final HomePageCacheStore _homePageCacheStore = const HomePageCacheStore();
  Future<void> _homeCacheWrite = Future<void>.value();

  Future<int?> _currentHomeAccountId() async {
    return (await getIt<UserDao>().getCurrentUser())?.userId;
  }

  Future<int?> _syncHomeAccount() async {
    final accountId = await _currentHomeAccountId();
    if (accountId != _homeAccountId) {
      _recentUpdatesCache = null;
      _recentUpdatesAt = null;
      _homeAccountId = accountId;
    }
    return accountId;
  }

  /// 依据「设置 → 首页刷新频率」判断缓存是否仍然新鲜。
  bool _cacheFresh(DateTime at) {
    final minutes = PreferencesRepository().homeRefreshMinutes;
    if (minutes < 0) {
      return true; // 不刷新：一直用缓存
    }
    if (minutes == 0) {
      return false; // 立刻刷新
    }
    return DateTime.now().difference(at).inSeconds < minutes * 60;
  }

  /// 最近更新里过滤 R17（设置开启时）。
  RecentUpdatesResponse _filterRecentR17(RecentUpdatesResponse response) {
    if (!PreferencesRepository().hideR17) {
      return response;
    }
    return RecentUpdatesResponse(
      code: response.code,
      msg: response.msg,
      groups: [
        for (final group in response.groups)
          group.where((item) => !item.r17).toList(),
      ],
    );
  }

  /// 章节点赞 / 取消点赞。
  Future<({bool ok, bool alreadyDone, int? num, String? msg})>
      setChapterThumbUp(
    int chapterId, {
    required bool up,
    required String csrfToken,
  }) {
    return MasiroApi.setChapterThumbUp(
      chapterId,
      up: up,
      csrfToken: csrfToken,
    );
  }

  /// 章节打赏。
  Future<({bool ok, String? msg})> rewardChapter({
    required int payUser,
    required int cost,
    required String csrfToken,
    required int chapterId,
  }) {
    return MasiroApi.rewardChapter(
      payUser: payUser,
      cost: cost,
      csrfToken: csrfToken,
      chapterId: chapterId,
    );
  }

  /// 章节当前点赞状态（数字 + 是否已点赞）。
  Future<({int? count, bool liked})> getChapterLikeState(int chapterId) {
    return MasiroApi.fetchChapterLikeState(chapterId);
  }

  /// 首页：最近更新。
  ///
  /// `data` 是第一组（翻译）与第二组（原创），对应站点上的两个切换项。
  /// 缓存 5 分钟：切换底部 tab 不会重复请求，下拉刷新时强制拉新。
  Future<RecentUpdatesResponse> getRecentUpdates({
    bool refresh = false,
  }) async {
    await _syncHomeAccount();
    final cached = _recentUpdatesCache;
    final at = _recentUpdatesAt;
    if (!refresh &&
        cached != null &&
        at != null &&
        _cacheFresh(at)) {
      return cached;
    }
    final response = await MasiroApi.getRecentUpdates();
    final filtered = _filterRecentR17(response);
    _recentUpdatesCache = filtered;
    _recentUpdatesAt = DateTime.now();
    return filtered;
  }

  Future<void> _updateHomeCache(
    int accountId, {
    HomeSections? sections,
    List<RecentUpdateItem>? randomItems,
  }) {
    final next = _homeCacheWrite.then((_) async {
      final current =
          await _homePageCacheStore.load(accountId) ?? const HomePageCacheData();
      final updated = HomePageCacheData(
        sections: sections ?? current.sections,
        randomItems: randomItems ?? current.randomItems,
      );
      if (jsonEncode(current.toJson()) == jsonEncode(updated.toJson())) {
        return;
      }
      await _homePageCacheStore.save(accountId, updated);
    });
    _homeCacheWrite = next.then<void>(
      (_) {},
      onError: (Object _) {},
    );
    return next;
  }

  /// 首页本地快照：上次 WebView 成功内容 + 随机推荐。设备本地，不参与同步。
  Future<HomePageCacheData> loadHomePageCache() async {
    final accountId = await _syncHomeAccount();
    if (accountId == null) {
      return const HomePageCacheData();
    }
    await _homeCacheWrite;
    final cached = await _homePageCacheStore.load(accountId);
    if (cached == null) {
      return const HomePageCacheData();
    }
    if (cached.sections.isNotEmpty && getIt.isRegistered<Logger>()) {
      getIt<Logger>().i(
        'home sections: source=cache '
        'announcements=${cached.sections.announcements.length} '
        'recommendations=${cached.sections.recommendations.length} '
        'forums=${cached.sections.forums.length} '
        'titles=${cached.sections.recommendations.map((e) => e.title).join("|")}',
      );
    }
    if (!PreferencesRepository().hideR17) {
      return cached;
    }
    return HomePageCacheData(
      sections: cached.sections,
      randomItems: cached.randomItems.where((item) => !item.r17).toList(),
    );
  }

  /// 首页板块的快速兜底：没有本地快照时先用静态 HTML，WebView 随后校验更新。
  Future<HomeSections> loadStaticHomeSections() async {
    final html = await MasiroApi.getAdminPageHtml();
    final sections = parseHomeSections(html);
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().i(
        'home sections: source=static html=${html.length} '
        'announcements=${sections.announcements.length} '
        'recommendations=${sections.recommendations.length} '
        'forums=${sections.forums.length} '
        'titles=${sections.recommendations.map((e) => e.title).join("|")}',
      );
    }
    return sections;
  }

  /// 首页板块 WebView 校验。成功才更新本地快照；失败保留已有缓存。
  Future<HomeSections?> refreshHomeSections() async {
    final accountId = await _syncHomeAccount();
    if (accountId == null) {
      return null;
    }
    if (isDesktop) {
      final html = await MasiroApi.getAdminPageHtml();
      final sections = parseHomeSections(html);
      if (await _currentHomeAccountId() != accountId) {
        return null;
      }
      await _updateHomeCache(accountId, sections: sections);
      if (getIt.isRegistered<Logger>()) {
        getIt<Logger>().i(
          'home sections: source=static html=${html.length} '
          'announcements=${sections.announcements.length} '
          'recommendations=${sections.recommendations.length} '
          'forums=${sections.forums.length} '
          'titles=${sections.recommendations.map((e) => e.title).join("|")}',
        );
      }
      return sections;
    }

    var webview =
        await HomeSectionsWebView.instance.fetch(accountId: accountId);
    if (webview == null) {
      // 第一次 WebView 超时后，等引擎/网络稍稳定再在后台试一次；不阻塞首页。
      if (getIt.isRegistered<Logger>()) {
        getIt<Logger>().w('home sections: webview retry');
      }
      await Future<void>.delayed(const Duration(seconds: 2));
      if (await _currentHomeAccountId() != accountId) {
        return null;
      }
      webview = await HomeSectionsWebView.instance.fetch(accountId: accountId);
    }
    if (webview == null) {
      if (getIt.isRegistered<Logger>()) {
        getIt<Logger>().w('home sections: source=webview-failed');
      }
      return null;
    }

    HomeSections? fallback;
    var htmlLength = 0;
    if (webview.announcements.isEmpty ||
        webview.recommendations.isEmpty ||
        webview.forums.isEmpty) {
      try {
        final html = await MasiroApi.getAdminPageHtml();
        htmlLength = html.length;
        fallback = parseHomeSections(html);
      } catch (error) {
        // 静态兜底也失败时保留已有快照，不能因为一次失败把已固定的板块删掉。
        await _homeCacheWrite;
        fallback = (await _homePageCacheStore.load(accountId))?.sections;
        if (getIt.isRegistered<Logger>()) {
          getIt<Logger>().w(
            'home sections: static fill failed, use cache: $error',
          );
        }
      }
    }
    if (await _currentHomeAccountId() != accountId) {
      return null;
    }
    final sections = mergeHomeSections(
      webview,
      fallback ?? HomeSections.empty,
    );
    await _updateHomeCache(accountId, sections: sections);
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().i(
        'home sections: source='
        '${fallback == null ? 'webview' : 'webview+static html=$htmlLength'} '
        'announcements=${sections.announcements.length} '
        'recommendations=${sections.recommendations.length} '
        'forums=${sections.forums.length} '
        'titles=${sections.recommendations.map((e) => e.title).join("|")}',
      );
    }
    return sections;
  }

  /// 调试：导出 /admin 在 WebView 里渲染后的真实 DOM 和推荐区块定位信息。
  /// 之前这里抓的是 Dio 静态 HTML，看不到手机 WebView 里的推荐池和响应式结构。
  Future<int> dumpHomeSections() async {
    final logger = getIt<Logger>();
    final accountId = await _currentHomeAccountId();
    if (accountId == null || accountId <= 0) {
      logger.w('home dom dump: no logged-in account');
      return 0;
    }
    final report =
        await HomeSectionsWebView.instance.dumpDom(accountId: accountId);
    if (report == null || report.isEmpty) {
      logger.w('home dom dump: webview unavailable');
      return 0;
    }
    logger.i('===== HOME WEBVIEW DOM (len=${report.length}) =====');
    var offset = 0;
    while (offset < report.length) {
      final end = offset + 1500 < report.length ? offset + 1500 : report.length;
      logger.i('home-webview-dom[$offset] ${report.substring(offset, end)}');
      offset = end;
    }
    logger.i('===== END HOME WEBVIEW DOM =====');
    return report.length;
  }

  /// 调试：抓公告列表页和首条公告详情页的原始 HTML。
  ///
  /// 公告列表/详情的 DOM 要用来写原生解析器；结果分片写入日志，token 会脱敏。
  Future<int> dumpAnnouncementPages() async {
    final logger = getIt<Logger>();
    final headers = <String, String>{
      'User-Agent': siteMobileUserAgent,
      'Accept':
          'text/html,application/xhtml+xml,application/xml;q=0.9,'
          'image/avif,image/webp,*/*;q=0.8',
      'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
    };

    var listHtml = '';
    try {
      listHtml = await MasiroApi.fetchPlain(
        'https://masiro.me/admin/announcementListShow',
        forceRefresh: true,
        headers: headers,
      );
    } catch (error) {
      logger.w('announcement list fetch failed: $error');
    }
    if (listHtml.isNotEmpty) {
      logger.i('===== ANNOUNCEMENT LIST HTML (len=${listHtml.length}) =====');
      _logDebugHtml(logger, 'announcement-list', listHtml);
      logger.i('===== END ANNOUNCEMENT LIST HTML =====');
    }

    var annId =
        RegExp(r'announcementPage\?ann_id=(\d+)').firstMatch(listHtml)?.group(1);
    if (annId == null) {
      final accountId = await _currentHomeAccountId();
      if (accountId != null && accountId > 0) {
        final cached = await const HomePageCacheStore().load(accountId);
        for (final item in cached?.sections.announcements ?? const <Announcement>[]) {
          final match = RegExp(r'announcementPage\?ann_id=(\d+)').firstMatch(item.url);
          if (match != null) {
            annId = match.group(1);
            break;
          }
        }
      }
    }
    if (annId == null) {
      logger.w('announcement detail: no ann_id found');
      return listHtml.length;
    }

    logger.i('announcement detail id=$annId');
    var detailHtml = '';
    try {
      detailHtml = await MasiroApi.fetchPlain(
        'https://masiro.me/admin/announcementPage?ann_id=$annId',
        forceRefresh: true,
        headers: headers,
      );
    } catch (error) {
      logger.w('announcement detail fetch failed: $error');
    }
    if (detailHtml.isNotEmpty) {
      logger.i('===== ANNOUNCEMENT DETAIL HTML (len=${detailHtml.length}) =====');
      _logDebugHtml(logger, 'announcement-detail', detailHtml);
      logger.i('===== END ANNOUNCEMENT DETAIL HTML =====');
    }
    return listHtml.length + detailHtml.length;
  }

  /// 调试：抓论坛列表、论坛详情和帖子详情的原始 HTML。
  Future<int> dumpForumList() => _dumpAdminHtmlPage(
        'forum-list',
        'FORUM LIST',
        'https://masiro.me/admin/forumList?type=2&page=2',
      );

  Future<int> dumpForumDetail() => _dumpAdminHtmlPage(
        'forum-detail',
        'FORUM DETAIL',
        'https://masiro.me/admin/forum?forum_id=38',
      );

  Future<int> dumpForumPost() => _dumpAdminHtmlPage(
        'forum-post',
        'FORUM POST',
        'https://masiro.me/admin/post?post_id=27766&page=1',
      );

  Future<int> _dumpAdminHtmlPage(
    String prefix,
    String label,
    String url,
  ) async {
    final logger = getIt<Logger>();
    var html = '';
    try {
      html = await MasiroApi.fetchPlain(
        url,
        forceRefresh: true,
        headers: _announcementHeaders,
      );
    } catch (error) {
      logger.w('$prefix fetch failed: $error');
      return 0;
    }
    if (html.isEmpty) {
      return 0;
    }
    logger.i('===== $label HTML (len=${html.length}) =====');
    _logDebugHtml(logger, prefix, html);
    logger.i('===== END $label HTML =====');
    return html.length;
  }

  /// 调试：抓取站点菜单里的排行榜/扭蛋入口，并逐页导出原始 HTML。
  ///
  /// 排行榜/扭蛋页面没有稳定的手写路径，先抓入口菜单里的链接，再逐个
  /// 读取页面。只记录菜单链接和目标页 HTML，不执行页面里的任何操作。
  Future<int> dumpSiteFeatures() async {
    final logger = getIt<Logger>();
    String adminHtml;
    try {
      adminHtml = await MasiroApi.getAdminPageHtml();
    } catch (error) {
      logger.w('site features admin fetch failed: $error');
      return 0;
    }
    if (adminHtml.isEmpty) {
      logger.w('site features admin html empty');
      return 0;
    }
    final document = html_parser.parse(adminHtml);
    const labels = <String>[
      '排行榜',
      '小说排行',
      '论坛排行',
      '翻译排行',
      '作者排行',
      '爱抖露榜',
      '土豪榜',
      '负豪榜',
      '战斗榜',
      '扭蛋',
      '蛋池',
      '扭蛋记录',
      '祈愿池',
      '祈愿记录',
      '道具商城',
      '样式商城',
    ];
    final pages = <({String label, String url})>[];
    final seen = <String>{};
    for (final anchor in document.querySelectorAll('a')) {
      final text = anchor.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      final rawHref = (anchor.attributes['href'] ?? '').trim();
      if (text.isEmpty || rawHref.isEmpty) {
        continue;
      }
      if (!labels.any((label) => text == label || text.contains(label))) {
        continue;
      }
      if (rawHref.startsWith('#') ||
          rawHref.startsWith('javascript:') ||
          rawHref.startsWith('mailto:')) {
        continue;
      }
      Uri? uri;
      try {
        uri = Uri.parse('https://masiro.me/admin').resolve(rawHref);
      } catch (_) {
        continue;
      }
      if (uri.host != 'masiro.me' ||
          !uri.path.startsWith('/admin') ||
          uri.path == '/admin' ||
          uri.path == '/admin/') {
        continue;
      }
      final url = uri.toString();
      if (!seen.add(url)) {
        continue;
      }
      pages.add((label: text, url: url));
      if (pages.length >= 40) {
        break;
      }
    }
    // 站点菜单是 JS 用上面的 JSON 渲染的，静态 HTML 里没有 <a> 链接；
    // 这里的路径来自 /admin 菜单配置（id/uri），直接补齐所有入口，
    // 这样即使菜单未渲染也能一次抓完。
    const knownPages = <({String label, String url})>[
      (label: '小说排行', url: 'https://masiro.me/admin/novelRank'),
      (label: '论坛排行', url: 'https://masiro.me/admin/forumRank'),
      (label: '翻译排行', url: 'https://masiro.me/admin/translatorRank'),
      (label: '作者排行', url: 'https://masiro.me/admin/authorRank'),
      (label: '爱抖露榜', url: 'https://masiro.me/admin/aidoruRank'),
      (label: '土豪榜', url: 'https://masiro.me/admin/tuhaoRank'),
      (label: '负豪榜', url: 'https://masiro.me/admin/fuhaoRank'),
      (label: '战斗榜', url: 'https://masiro.me/admin/guguRank'),
      (label: '蛋池', url: 'https://masiro.me/admin/gachiyaIndex'),
      (label: '扭蛋记录', url: 'https://masiro.me/admin/gachiyaRecords'),
      (label: '祈愿池', url: 'https://masiro.me/admin/wishingPondIndex'),
      (label: '祈愿记录', url: 'https://masiro.me/admin/wishingPondRecords'),
      (label: '道具商城', url: 'https://masiro.me/admin/itemShopIndex'),
      (label: '样式商城', url: 'https://masiro.me/admin/styleShopIndex'),
    ];
    for (final page in knownPages) {
      if (pages.every((existing) => existing.url != page.url)) {
        pages.add(page);
      }
    }
    logger.i('===== SITE FEATURE LINKS (${pages.length}) =====');
    for (final page in pages) {
      logger.i('${page.label} => ${page.url}');
    }
    for (final anchor in document.querySelectorAll('a')) {
      final text = anchor.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      final href = (anchor.attributes['href'] ?? '').trim();
      if (text.isEmpty || href.isEmpty || !href.contains('/admin')) {
        continue;
      }
      if (text.length > 80 || href.length > 240) {
        continue;
      }
      logger.i('admin-link: $text => $href');
    }
    logger.i('===== END SITE FEATURE LINKS =====');
    if (pages.isEmpty) {
      logger.i('===== SITE ADMIN HTML (no feature links found) =====');
      _logDebugHtml(logger, 'site-admin', adminHtml);
      logger.i('===== END SITE ADMIN HTML =====');
    }
    var capturedPages = 0;
    for (final page in pages) {
      try {
        final html = await MasiroApi.fetchPlain(
          page.url,
          forceRefresh: true,
          headers: _announcementHeaders,
        );
        if (html.isEmpty) {
          logger.w('site feature empty ${page.label} ${page.url}');
          continue;
        }
        logger.i(
          '===== SITE FEATURE HTML ${page.label} url=${page.url} '
          'len=${html.length} =====',
        );
        _logDebugHtml(logger, 'site-feature', html);
        logger.i('===== END SITE FEATURE HTML ${page.label} =====');
        capturedPages++;
      } catch (error) {
        logger.w('site feature fetch failed ${page.label} ${page.url}: $error');
      }
    }
    logger.i('site feature pages captured=$capturedPages');
    return capturedPages;
  }

  /// 论坛列表页。
  Future<ForumListPage> getForumList({
    int page = 1,
    String keyword = '',
  }) async {
    final query = Uri(
      queryParameters: {
        'type': '2',
        'keyword': keyword,
        'page': '$page',
      },
    ).query;
    final html = await MasiroApi.fetchPlain(
      'https://masiro.me/admin/forumList?$query',
      forceRefresh: true,
      headers: _announcementHeaders,
    );
    return parseForumListPage(html, page: page);
  }

  /// 论坛收藏页：一次返回「论坛」和「帖子」两个子标签。
  Future<PostCollectionData> getPostCollection() async {
    final html = await MasiroApi.fetchPlain(
      'https://masiro.me/admin/postCollection',
      forceRefresh: true,
      headers: _announcementHeaders,
    );
    return parsePostCollection(html);
  }

  /// 论坛详情头部（帖子列表另走 loadMorePost）。
  Future<ForumDetail> getForumDetail(int forumId) async {
    final html = await MasiroApi.fetchPlain(
      'https://masiro.me/admin/forum?forum_id=$forumId',
      forceRefresh: true,
      headers: _announcementHeaders,
    );
    return parseForumDetail(html, forumId: forumId);
  }

  /// 论坛帖子列表：POST /admin/loadMorePost。
  Future<List<ForumPostItem>> loadForumPosts({
    required int forumId,
    required String csrfToken,
    required int page,
    int type = 1,
    int order = 1,
    String keyword = '',
  }) async {
    final json = await MasiroApi.loadForumPosts(
      forumId: forumId,
      page: page,
      type: type,
      order: order,
      keyword: keyword,
      csrfToken: csrfToken,
    );
    final code = json['code'];
    if (code != null && code != 1 && code != '1') {
      throw StateError('论坛帖子加载失败');
    }
    return parseForumPostsJson(json, forumId: forumId);
  }

  /// 帖子页：正常帖子或付费墙。
  Future<ForumPostAccess> getForumPostAccess(int postId) async {
    final html = await MasiroApi.fetchPlain(
      'https://masiro.me/admin/post?post_id=$postId&page=1',
      forceRefresh: true,
      headers: _announcementHeaders,
    );
    final access = parseForumPostAccess(html, postId: postId);
    if (access == null) {
      throw StateError('帖子详情解析失败');
    }
    final detail = access.detail;
    if (detail != null && detail.csrfToken.isNotEmpty) {
      _csrfTokens['p$postId'] = detail.csrfToken;
    }
    return access;
  }

  /// 帖子主楼（只返回正常帖子，供旧调用方使用）。
  Future<ForumPostDetail> getForumPost(int postId) async {
    final access = await getForumPostAccess(postId);
    final detail = access.detail;
    if (detail == null) {
      throw StateError('帖子需要支付，无法直接返回主楼');
    }
    return detail;
  }

  /// 支付付费帖子（与付费章节共用 /admin/pay，但使用帖子 Referer）。
  Future<String> purchasePaidPost(ForumPostPaywall paywall) async {
    final response = await MasiroApi.pay(
      chapterId: paywall.objectId,
      cost: paywall.cost,
      type: paywall.type,
      csrfToken: paywall.csrfToken,
      referer: 'https://masiro.me/admin/post?post_id=${paywall.postId}',
    );
    return response.code == 1 ? response.msg : throw Exception(response.msg);
  }

  /// 点赞/取消点赞论坛帖子（type=3）。
  Future<({bool ok, bool alreadyDone, int? num, String? msg})> setPostLike({
    required int postId,
    required bool liked,
    String? csrfToken,
  }) async {
    var token = csrfToken?.trim() ?? '';
    if (token.isEmpty) {
      token = _csrfTokens['p$postId'] ?? '';
    }
    if (token.isEmpty) {
      final html = await MasiroApi.fetchPlain(
        'admin/post?post_id=$postId&page=1',
      );
      token = _tokenFromHtml(html);
      _readUserId(html);
      if (token.isNotEmpty) {
        _csrfTokens['p$postId'] = token;
      }
    }
    if (token.isEmpty) {
      return (
        ok: false,
        alreadyDone: false,
        num: null,
        msg: '无法获取点赞 token，请重新打开页面',
      );
    }
    return MasiroApi.setPostThumbUp(
      postId: postId,
      liked: liked,
      csrfToken: token,
    );
  }

  /// 收藏/取消收藏帖子。
  Future<({bool ok, String? msg})> setPostCollected({
    required int postId,
    required bool collected,
  }) {
    return MasiroApi.setPostCollected(
      postId: postId,
      collected: collected,
    );
  }

  /// 帖子评分。
  Future<({bool ok, int? remainingPoint, String? msg})> ratePost({
    required int postId,
    required int point,
    required String memo,
    required bool sendNotice,
    required String csrfToken,
  }) {
    return MasiroApi.ratePost(
      postId: postId,
      point: point,
      memo: memo,
      sendNotice: sendNotice,
      csrfToken: csrfToken,
    );
  }

  /// 发帖评论/回复。
  Future<({bool ok, String? msg})> postPostComment({
    required int postId,
    required int forumId,
    required String content,
    int parentId = 0,
    int topId = 0,
    int replyUser = 0,
    int page = 1,
    bool onlyAuthor = false,
    List<int> atUserIds = const [],
  }) async {
    final key = 'p$postId';
    var token = _csrfTokens[key];
    if (token == null || token.isEmpty) {
      final html = await MasiroApi.fetchPlain(
        'admin/post?post_id=$postId&page=$page',
      );
      token = _tokenFromHtml(html);
      _readUserId(html);
      if (token.isNotEmpty) {
        _csrfTokens[key] = token;
      }
    }
    if (token.isEmpty) {
      return (ok: false, msg: '无法获取评论 token，请重新打开页面');
    }
    final result = await MasiroApi.postPostComment(
      postId: postId,
      forumId: forumId,
      content: content,
      csrfToken: token,
      parentId: parentId,
      topId: topId,
      replyUser: replyUser,
      page: page,
      read: postCommentReadParam(onlyAuthor: onlyAuthor),
      atUserIds: atUserIds,
    );
    if (!result.ok && result.msg == 'csrf') {
      final html = await MasiroApi.fetchPlain(
        'admin/post?post_id=$postId&page=$page',
      );
      final fresh = _tokenFromHtml(html);
      if (fresh.isNotEmpty) {
        _csrfTokens[key] = fresh;
        return MasiroApi.postPostComment(
          postId: postId,
          forumId: forumId,
          content: content,
          csrfToken: fresh,
          parentId: parentId,
          topId: topId,
          replyUser: replyUser,
          page: page,
          read: postCommentReadParam(onlyAuthor: onlyAuthor),
          atUserIds: atUserIds,
        );
      }
    }
    return result;
  }

  Future<({bool ok, int? postId, String? msg})> createForumPost({
    required int forumId,
    required int type,
    required String title,
    required String content,
    required String csrfToken,
    String hb = '',
    String splitNumber = '',
    String rate = '',
    String cost = '',
    List<int> atUserIds = const [],
  }) {
    return MasiroApi.createForumPost(
      forumId: forumId,
      type: type,
      title: title,
      content: content,
      csrfToken: csrfToken,
      hb: hb,
      splitNumber: splitNumber,
      rate: rate,
      cost: cost,
      atUserIds: atUserIds,
    );
  }

  Future<({bool ok, String? msg})> editForumPost({
    required int postId,
    required int forumId,
    required String content,
    required String csrfToken,
  }) {
    return MasiroApi.editForumPost(
      postId: postId,
      forumId: forumId,
      content: content,
      csrfToken: csrfToken,
    );
  }

  Future<({bool ok, String? msg})> editForumPostTitle({
    required int postId,
    required String title,
  }) {
    return MasiroApi.editForumPostTitle(postId: postId, title: title);
  }

  Future<({bool ok, String? msg})> setForumPostNotice({
    required int postId,
    required bool closed,
  }) {
    return MasiroApi.setForumPostNotice(postId: postId, closed: closed);
  }

  Future<({bool ok, String? msg})> setForumPostLevelLimit({
    required int postId,
    required int level,
  }) {
    return MasiroApi.setForumPostLevelLimit(postId: postId, level: level);
  }

  Future<({bool ok, String? msg})> unlimitForumPostLevel({
    required int postId,
  }) {
    return MasiroApi.unlimitForumPostLevel(postId: postId);
  }

  Future<({bool ok, String? msg})> setForumPostCost({
    required int postId,
    required int cost,
  }) {
    return MasiroApi.setForumPostCost(postId: postId, cost: cost);
  }

  Future<({bool ok, String? msg})> unlimitForumPostCost({
    required int postId,
  }) {
    return MasiroApi.unlimitForumPostCost(postId: postId);
  }

  Future<({bool ok, String? msg})> deleteForumPost({
    required int postId,
  }) {
    return MasiroApi.deleteForumPost(postId: postId);
  }

  Future<({bool ok, String? url, String? msg})> uploadForumPostImage({
    required String filePath,
    required String csrfToken,
  }) {
    return MasiroApi.uploadCommentImage(
      filePath: filePath,
      csrfToken: csrfToken,
      fileName: filePath.split('/').last,
    );
  }

  Future<MyItemsPage> loadMyItemsPage() async {
    final html = await MasiroApi.fetchSitePage(
      'https://masiro.me/admin/myItemBox',
    );
    return parseMyItemsPage(html);
  }

  Future<MyStylesPage> loadMyStylesPage() async {
    final html = await MasiroApi.fetchSitePage(
      'https://masiro.me/admin/myStyle',
    );
    return parseMyStylesPage(html);
  }

  Future<SiteTablePage> loadSiteTablePage({
    required String url,
    required String fallbackTitle,
  }) async {
    final html = await MasiroApi.fetchSitePage(url);
    return parseSiteTablePage(html, fallbackTitle: fallbackTitle);
  }

  Future<
      ({
        bool ok,
        String? msg,
        int? num,
        int? result,
        String? html,
      })> useItem({
    required int id,
    required int type,
    required String csrfToken,
    String name = '',
    String objId = '',
    String notice = '',
  }) {
    return MasiroApi.useItem(
      id: id,
      type: type,
      csrfToken: csrfToken,
      name: name,
      objId: objId,
      notice: notice,
    );
  }

  Future<({bool ok, String? msg})> editAuctionPrice({
    required int id,
    required int price,
    required String csrfToken,
  }) {
    return MasiroApi.editAuctionPrice(
      id: id,
      price: price,
      csrfToken: csrfToken,
    );
  }

  Future<bool> chooseStyle({required int id, required int type}) {
    return MasiroApi.chooseStyle(id: id, type: type);
  }

  /// 拉取并解析站点普通表单；accountId 大于 0 时同时写入本机缓存。
  Future<SiteFormPage?> loadSiteForm(String url, {int accountId = 0}) async {
    final html = await MasiroApi.fetchSitePage(
      url,
      timeout: const Duration(seconds: 15),
    );
    final form = parseSiteFormPage(html);
    if (form != null && accountId > 0) {
      await const SiteFormCacheStore().save(accountId, url, html);
    }
    return form;
  }

  /// 读取上次成功拉取的表单 HTML，用于首屏快速显示。
  Future<SiteFormPage?> loadCachedSiteForm({
    required String url,
    required int accountId,
  }) async {
    final html = await const SiteFormCacheStore().load(accountId, url);
    if (html == null) {
      return null;
    }
    return parseSiteFormPage(html);
  }

  /// 提交站点普通表单。返回值中的 msg 为站点校验信息。
  Future<({bool ok, String? msg})> submitSiteForm({
    required SiteFormPage form,
    required Map<String, String> values,
    String referer = 'https://masiro.me/admin',
  }) {
    final fields = <String, String>{...form.hiddenValues, ...values};
    return MasiroApi.submitSiteForm(
      action: form.action,
      fields: fields,
      referer: referer,
    );
  }

  /// 删除自己的帖子评论。
  Future<({bool ok, String? msg})> deletePostComment({
    required int postId,
    required int commentId,
    required int page,
  }) async {
    final key = 'p$postId';
    var token = _csrfTokens[key];
    if (token == null || token.isEmpty) {
      final html = await MasiroApi.fetchPlain(
        'admin/post?post_id=$postId&page=$page',
      );
      token = _tokenFromHtml(html);
      _readUserId(html);
      if (token.isNotEmpty) {
        _csrfTokens[key] = token;
      }
    }
    if (token.isEmpty) {
      return (ok: false, msg: '无法获取评论 token，请重新打开页面');
    }
    return MasiroApi.deletePostComment(
      postId: postId,
      commentId: commentId,
      page: page,
      csrfToken: token,
    );
  }

  /// 帖子评论分页。
  Future<PagedData<Comment>> getPostComments({
    required int postId,
    required int page,
    int pageSize = 10,
    bool onlyAuthor = false,
  }) async {
    final response = await MasiroApi.getPostComments(
      postId: postId,
      page: page,
      pageSize: pageSize,
      onlyAuthor: onlyAuthor,
    );
    return pagedCommentResponseToModel(response, page, pageSize);
  }

  /// 关注/取消关注论坛。
  Future<({bool ok, String? msg})> setForumFollow({
    required int forumId,
    required bool follow,
    String? csrfToken,
  }) {
    return MasiroApi.setForumFollow(
      forumId: forumId,
      follow: follow,
      csrfToken: csrfToken,
    );
  }

  Map<String, String> get _announcementHeaders => <String, String>{
        'User-Agent': siteMobileUserAgent,
        'Accept':
            'text/html,application/xhtml+xml,application/xml;q=0.9,'
            'image/avif,image/webp,*/*;q=0.8',
        'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
        'Referer': 'https://masiro.me/admin',
      };

  /// 蛋池页面（含四个蛋池标签）。
  Future<GachaIndexPage> getGachaIndex() async {
    final html = await MasiroApi.fetchPlain(
      'https://masiro.me/admin/gachiyaIndex',
      forceRefresh: true,
      headers: _announcementHeaders,
    );
    if (html.isEmpty) {
      throw StateError('蛋池页面为空');
    }
    return parseGachaIndexPage(html);
  }

  Future<GachaRecordsPage> getGachaRecords() async {
    final html = await MasiroApi.fetchPlain(
      'https://masiro.me/admin/gachiyaRecords',
      forceRefresh: true,
      headers: _announcementHeaders,
    );
    if (html.isEmpty) {
      throw StateError('扭蛋记录页面为空');
    }
    return parseGachaRecordsPage(html);
  }

  Future<WishingPage> getWishingPage() async {
    final html = await MasiroApi.fetchPlain(
      'https://masiro.me/admin/wishingPondIndex',
      forceRefresh: true,
      headers: _announcementHeaders,
    );
    if (html.isEmpty) {
      throw StateError('祈愿池页面为空');
    }
    return parseWishingPage(html);
  }

  Future<WishingRecordsPage> getWishingRecords() async {
    final html = await MasiroApi.fetchPlain(
      'https://masiro.me/admin/wishingPondRecords',
      forceRefresh: true,
      headers: _announcementHeaders,
    );
    if (html.isEmpty) {
      throw StateError('祈愿记录页面为空');
    }
    return parseWishingRecordsPage(html);
  }

  /// 商城页面。keyword / order / page 都是站点页面的查询参数。
  Future<ShopPage> getShopPage(
    ShopKind kind, {
    int page = 1,
    String keyword = '',
    String order = '',
  }) async {
    final query = <String, String>{
      if (keyword.trim().isNotEmpty) 'keyword': keyword.trim(),
      if (order.isNotEmpty) 'order': order,
      if (page > 1) 'page': '$page',
    };
    final uri = Uri.parse(kind.url).replace(queryParameters: query);
    final html = await MasiroApi.fetchPlain(
      uri.toString(),
      forceRefresh: true,
      headers: _announcementHeaders,
    );
    if (html.isEmpty) {
      throw StateError('${kind.label}页面为空');
    }
    return parseShopPage(html);
  }

  Future<GachaDrawResult> drawGacha({
    required int gid,
    required int num,
    required String csrfToken,
  }) {
    return MasiroApi.drawGacha(gid: gid, num: num, csrfToken: csrfToken);
  }

  Future<WishingActionResult> drawWishing({
    required int cost,
    required String csrfToken,
  }) {
    return MasiroApi.drawWishing(cost: cost, csrfToken: csrfToken);
  }

  Future<ShopActionResult> buyShopItem({
    required int id,
    required int price,
    required String csrfToken,
    required ShopKind kind,
  }) {
    return MasiroApi.buyShopItem(
      id: id,
      price: price,
      csrfToken: csrfToken,
      referer: kind.referer,
    );
  }

  /// 排行榜页面：/admin/<endpoint>。
  Future<RankingPage> getRankingPage(RankingCategory category) async {
    final html = await MasiroApi.fetchPlain(
      category.url,
      forceRefresh: true,
      headers: _announcementHeaders,
    );
    if (html.isEmpty) {
      throw StateError('排行榜页面为空');
    }
    return parseRankingPage(html);
  }

  /// 原生公告列表：抓 /admin/announcementListShow 并解析。
  Future<List<AnnouncementListItem>> getAnnouncementList() async {
    final html = await MasiroApi.fetchPlain(
      'https://masiro.me/admin/announcementListShow',
      forceRefresh: true,
      headers: _announcementHeaders,
    );
    final items = parseAnnouncementList(html);
    if (items.isEmpty && !html.contains('公告一览')) {
      throw StateError('公告列表解析失败');
    }
    return items;
  }

  /// 原生公告详情：抓 /admin/announcementPage?ann_id=... 并解析。
  Future<AnnouncementDetail> getAnnouncementDetail(int announcementId) async {
    final html = await MasiroApi.fetchPlain(
      'https://masiro.me/admin/announcementPage?ann_id=$announcementId',
      forceRefresh: true,
      headers: _announcementHeaders,
    );
    final detail = parseAnnouncementDetail(html, announcementId: announcementId);
    if (detail == null) {
      throw StateError('公告详情解析失败');
    }
    return detail;
  }

  void _logDebugHtml(Logger logger, String prefix, String html) {
    final safe = _redactDebugHtml(html);
    var offset = 0;
    while (offset < safe.length) {
      final end = offset + 1500 < safe.length ? offset + 1500 : safe.length;
      logger.i('$prefix[$offset] ${safe.substring(offset, end)}');
      offset = end;
    }
  }

  String _redactDebugHtml(String html) {
    var safe = html;
    safe = safe.replaceAll(
      RegExp(r'name="_token"[^>]*value="[^"]*"', caseSensitive: false),
      'name="_token" value="***"',
    );
    safe = safe.replaceAll(
      RegExp(r'value="[^"]*"[^>]*name="_token"', caseSensitive: false),
      'value="***" name="_token"',
    );
    safe = safe.replaceAllMapped(
      RegExp(r'''(_token=)[^&\s"\'<>]*'''),
      (match) => '${match.group(1)}***',
    );
    safe = safe.replaceAllMapped(
      RegExp(r'("_token"\s*:\s*")[^"]*"'),
      (match) => '${match.group(1)}***"',
    );
    safe = safe.replaceAll(
      RegExp(r'name="password"[^>]*value="[^"]*"', caseSensitive: false),
      'name="password" value="***"',
    );
    return safe;
  }

  /// 收藏 / 取消收藏。
  Future<bool> setCollected(int novelId, {required bool collected}) async {
    return MasiroApi.setCollected(novelId, collected: collected);
  }

  /// 首页：随机推荐。成功才更新本地快照；失败保留旧内容。
  Future<List<RecentUpdateItem>> getRandomNovels() async {
    final accountId = await _syncHomeAccount();
    final items = await MasiroApi.getRandomNovels();
    if (accountId != null && await _currentHomeAccountId() == accountId) {
      await _updateHomeCache(accountId, randomItems: items);
    }
    if (!PreferencesRepository().hideR17) {
      return items;
    }
    return items.where((item) => !item.r17).toList();
  }

  /// 调试：抓小说详情页里收藏按钮区域（`.btn-box`）与所有 form。
  Future<int> dumpCollectForm() async {
    final logger = getIt<Logger>();
    logger.i('===== COLLECT FORM PROBE =====');
    try {
      final html = await MasiroApi.fetchPlain('admin/novelView?novel_id=1237')
          .timeout(const Duration(seconds: 10));
      logger.i('--- btn-box ---');
      logger.i(htmlWindow(html, 'btn-box', before: 100, after: 1200));
      logger.i('--- form ---');
      logger.i(htmlWindow(html, '<form', before: 50, after: 500));
      logger.i('--- collectionNovel / collect ---');
      logger.i(htmlWindow(html, 'collection', before: 150, after: 400));
      logger.i('--- csrf ---');
      logger.i(htmlWindow(html, 'csrf', before: 100, after: 250));
    } catch (e) {
      logger.w('collect form probe failed: $e');
    }
    logger.i('===== END COLLECT FORM PROBE =====');
    return 0;
  }

  /// 调试：带 5 秒超时探测随机推荐与收藏接口，失败即跳过，绝不卡界面。
  Future<int> dumpProbe() async {
    final logger = getIt<Logger>();
    logger.i('===== SAFE PROBE START =====');
    const candidates = <String>[
      'admin/randomNovels',
      'admin/randomNovel',
      'admin/getRandomNovels',
      'admin/novels/random',
      'admin/random',
      'admin/novelRank',
      'admin/loadMoreNovels?page=1&random=1',
    ];
    for (final path in candidates) {
      final started = DateTime.now();
      try {
        final body = await MasiroApi.fetchPlain(path)
            .timeout(const Duration(seconds: 5));
        final ms = DateTime.now().difference(started).inMilliseconds;
        logger.i(
          '[$path] ${body.length} chars ${ms}ms'
          '${body.isEmpty ? '' : ' · ${body.substring(0, body.length > 160 ? 160 : body.length)}'}',
        );
      } catch (e) {
        logger.w('[$path] failed: $e');
      }
    }
    try {
      final detail = await MasiroApi.fetchPlain('admin/novelView?novel_id=1237')
          .timeout(const Duration(seconds: 8));
      for (final keyword in ['收藏', 'collection', 'csrf']) {
        logger.i('--- 详情页：$keyword ---');
        logger.i(htmlWindow(detail, keyword, before: 150, after: 300));
      }
    } catch (e) {
      logger.w('novelView probe failed: $e');
    }
    logger.i('===== SAFE PROBE END =====');
    return 0;
  }

  /// 调试：把「所有小说」页里标签输入框附近的 HTML 打出来。
  Future<int> dumpFilterForm() async {
    final logger = getIt<Logger>();
    final html = await MasiroApi.fetchNovelsPageHtml();
    final window = htmlWindow(html, 'ck-t');
    logger.i('===== CK-T RAW HTML (html=${html.length} bytes) =====');
    logger.i(window);
    logger.i('===== END CK-T RAW HTML =====');
    logger.i('===== ORDER RAW HTML =====');
    logger.i(htmlWindow(html, 'nv-order'));
    logger.i('===== END ORDER RAW HTML =====');
    // 排序的取值写在 novels.js 里，一并抓回来
    try {
      final js = await MasiroApi.fetchPlain(
        'https://masiro.me/js/novels.js?timestamp=1733085930',
      );
      for (final line in js.split('\n')) {
        if (line.contains('order') || line.contains('Order')) {
          logger.i('NJ-ORDER: ${line.trim()}');
        }
      }
    } catch (e) {
      logger.w('novels.js fetch failed: $e');
    }
    return window.length;
  }

  /// 调试：打印 recentUpdates 的原始响应（首页要用的接口）。
  Future<int> dumpRecentUpdates() async {
    final logger = getIt<Logger>();
    final response = await MasiroApi.getRecentUpdates();
    logger.i('===== RECENT UPDATES GROUPS (${response.groups.length}) =====');
    for (var i = 0; i < response.groups.length; i++) {
      final group = response.groups[i];
      final sample = group.isEmpty ? '（空）' : group.first.title;
      logger.i('group[$i] 条数=${group.length} 首条=$sample');
      if (group.isNotEmpty) {
        final first = group.first;
        logger.i(
          '  fields: id=${first.novelId} time=${first.updatedAt} '
          'chapter=${first.chapterContent}',
        );
      }
    }
    logger.i('===== END RECENT UPDATES =====');
    return response.groups.length;
  }

  Future<Profile> getProfile() async {
    final response = await MasiroApi.getProfile();
    return profileResponseToProfile(response);
  }

  Future<String> signIn() async {
    final response = await MasiroApi.dailySignIn();
    return response.msg;
  }

  final Map<String, String> _csrfTokens = {};

  /// 当前账号 uid（从页面 `.user_id` 解析，用于判断「自己的评论」）。
  int? myUserId;

  /// 确保拿到当前账号 uid（评论删除按钮要用），顺带缓存 token。
  Future<int?> ensureMyUserId({int? chapterId, int? novelId}) async {
    if (myUserId != null) {
      return myUserId;
    }
    final key = chapterId != null ? 'c$chapterId' : 'n$novelId';
    final html = await MasiroApi.fetchPlain(
      chapterId != null
          ? 'admin/novelReading?cid=$chapterId'
          : 'admin/novelView?novel_id=$novelId',
    );
    _readUserId(html);
    final token = _tokenFromHtml(html);
    if (token.isNotEmpty) {
      _csrfTokens[key] = token;
    }
    return myUserId;
  }

  /// 上传评论图片（需要页面 token）。
  Future<({bool ok, String? url, String? msg})> uploadCommentImage({
    required String filePath,
    required int? chapterId,
    required int? novelId,
    int? postId,
  }) async {
    final key = postId != null
        ? 'p$postId'
        : chapterId != null
            ? 'c$chapterId'
            : 'n$novelId';
    var token = _csrfTokens[key];
    if (token == null || token.isEmpty) {
      final html = await MasiroApi.fetchPlain(
        postId != null
            ? 'admin/post?post_id=$postId'
            : chapterId != null
                ? 'admin/novelReading?cid=$chapterId'
                : 'admin/novelView?novel_id=$novelId',
      );
      token = _tokenFromHtml(html);
      if (token.isNotEmpty) {
        _csrfTokens[key] = token;
      }
    }
    if (token.isEmpty) {
      return (ok: false, url: null, msg: '无法获取上传 token');
    }
    return MasiroApi.uploadCommentImage(
      filePath: filePath,
      csrfToken: token,
      fileName: filePath.split('/').last,
    );
  }

  /// 举报评论。
  Future<({bool ok, String? msg})> reportComment({
    required int commentId,
    required int tipOffUser,
    required int commentType,
    required String reason,
  }) {
    return MasiroApi.reportComment(
      commentId: commentId,
      tipOffUser: tipOffUser,
      commentType: commentType,
      reason: reason,
    );
  }

  /// 删除自己的评论。
  Future<({bool ok, String? msg})> deleteComment({
    required int? chapterId,
    required int? novelId,
    required int commentId,
    required int page,
  }) async {
    final key = chapterId != null ? 'c$chapterId' : 'n$novelId';
    var token = _csrfTokens[key];
    if (token == null || token.isEmpty) {
      final html = await MasiroApi.fetchPlain(
        chapterId != null
            ? 'admin/novelReading?cid=$chapterId'
            : 'admin/novelView?novel_id=$novelId',
      );
      token = _tokenFromHtml(html);
      _readUserId(html);
      if (token.isNotEmpty) {
        _csrfTokens[key] = token;
      }
    }
    if (token.isEmpty) {
      return (ok: false, msg: '无法获取评论 token，请重新打开页面');
    }
    return MasiroApi.deleteComment(
      chapterId: chapterId,
      novelId: novelId,
      commentId: commentId,
      page: page,
      csrfToken: token,
    );
  }

  /// 搜索用户（@ 用）。
  Future<List<({int id, String name, String? avatar})>> searchUsers(
    String keyword,
  ) {
    return MasiroApi.searchUsers(keyword);
  }

  /// 按名字找作品 [novelId] 的作者或译者，找不到返回 null。
  ///
  /// 同名的未必是本人（如翻译作品的原作者），要资历里有这部作品才算。
  /// 作品的作者名常带备注（如「某某（b站UID…）」），全名找不到时去掉括号再找。
  Future<int?> findUserIdByName(String name, {required int novelId}) async {
    final full = name.trim();
    final plain = full.replaceAll(RegExp(r'[（(【\[].*$'), '').trim();
    final checked = <int>{};
    for (final keyword in {full, plain}) {
      if (keyword.isEmpty) {
        continue;
      }
      for (final user in await searchUsers(keyword)) {
        if (user.name.trim().toLowerCase() != keyword.toLowerCase() ||
            !checked.add(user.id)) {
          continue;
        }
        final books = await getUserCenterBooks(user.id);
        if ([...books.original, ...books.translated]
            .any((book) => book.id == novelId)) {
          return user.id;
        }
      }
    }
    return null;
  }

  /// 回查第一页评论，确认内容是否已经发出去（用于「500 但实际成功」）。
  Future<bool> _commentExists({
    required int? chapterId,
    required int? novelId,
    required String text,
  }) async {
    final plain = text
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (plain.isEmpty) {
      return false;
    }
    final needle = plain.substring(0, plain.length < 10 ? plain.length : 10);
    try {
      final paged = chapterId != null
          ? await getChapterComments(
              chapterId: chapterId,
              page: 1,
              pageSize: 10,
            )
          : await getNovelComments(novelId: novelId!, page: 1, pageSize: 10);
      for (final comment in paged.data) {
        if (comment.content.contains(needle)) {
          return true;
        }
        for (final reply in comment.replies) {
          if (reply.content.contains(needle)) {
            return true;
          }
        }
      }
    } catch (_) {
      return false;
    }
    return false;
  }

  String _tokenFromHtml(String html) {
    return RegExp(
          r'''<meta[^>]*name=["']csrf-token["'][^>]*content=["']([^"']+)["']''',
          caseSensitive: false,
        ).firstMatch(html)?.group(1) ??
        RegExp(
          r'''name=["']_token["'][^>]*value=["']([^"']+)["']''',
          caseSensitive: false,
        ).firstMatch(html)?.group(1) ??
        RegExp(
          r'''value=["']([^"']+)["'][^>]*name=["']_token["']''',
          caseSensitive: false,
        ).firstMatch(html)?.group(1) ??
        '';
  }

  void _readUserId(String html) {
    final match = RegExp(r'class="user_id"\s+value="(\d+)"').firstMatch(html) ??
        RegExp(r'value="(\d+)"\s+class="user_id"').firstMatch(html);
    final id = int.tryParse(match?.group(1) ?? '');
    if (id != null) {
      myUserId = id;
    }
  }

  /// 发表评论 / 回复（token 按页面缓存，避免重复拉 HTML）。
  Future<({bool ok, String? msg})> postComment({
    required int? chapterId,
    required int? novelId,
    required String content,
    int parentId = 0,
    int topId = 0,
    int replyUser = 0,
    List<int> atUserIds = const [],
  }) async {
    final key = chapterId != null ? 'c$chapterId' : 'n$novelId';
    var token = _csrfTokens[key];
    if (token == null || token.isEmpty) {
      final html = await MasiroApi.fetchPlain(
        chapterId != null
            ? 'admin/novelReading?cid=$chapterId'
            : 'admin/novelView?novel_id=$novelId',
      );
      token = _tokenFromHtml(html);
      _readUserId(html);
      if (token.isNotEmpty) {
        _csrfTokens[key] = token;
      }
    }
    if (token.isEmpty) {
      return (ok: false, msg: '无法获取评论 token，请重新打开页面');
    }
    var result = await MasiroApi.postComment(
      chapterId: chapterId,
      novelId: novelId,
      content: content,
      csrfToken: token,
      parentId: parentId,
      topId: topId,
      replyUser: replyUser,
      atUserIds: atUserIds,
    );
    if (!result.ok &&
        (result.msg ?? '').startsWith('HTTP 5') &&
        await _commentExists(chapterId: chapterId, novelId: novelId, text: content)) {
      // 站点把评论写进去了，但响应是 500（服务端后续处理出错）：按成功算
      return (ok: true, msg: null);
    }
    if (!result.ok && result.msg == 'csrf') {
      // token 过期：重新取一次再发
      final fresh = await MasiroApi.fetchPlain(
        chapterId != null
            ? 'admin/novelReading?cid=$chapterId'
            : 'admin/novelView?novel_id=$novelId',
      ).then(_tokenFromHtml);
      if (fresh.isNotEmpty) {
        _csrfTokens[key] = fresh;
        result = await MasiroApi.postComment(
          chapterId: chapterId,
          novelId: novelId,
          content: content,
          csrfToken: fresh,
          parentId: parentId,
          topId: topId,
          replyUser: replyUser,
          atUserIds: atUserIds,
        );
      }
    }
    return result;
  }

  Future<({bool ok, String? msg})> setUserFollow({
    required int userId,
    required bool follow,
  }) {
    return MasiroApi.setUserFollow(userId: userId, follow: follow);
  }

  Future<({bool ok, String? msg})> payUser({
    required int userId,
    required int cost,
    required String csrfToken,
  }) {
    return MasiroApi.payUser(
      userId: userId,
      cost: cost,
      csrfToken: csrfToken,
    );
  }

  /// 解析站点 user-badge.js，只取当前主页用到的徽章定义。
  Future<Map<int, UserCenterBadgeDefinition>> getBadgeDefinitions({
    required String scriptUrl,
    required Iterable<int> ids,
  }) async {
    final requested = ids.where((id) => id > 0).toSet();
    if (requested.isEmpty) {
      return const {};
    }
    var url = scriptUrl.trim();
    if (url.isEmpty) {
      url = 'https://masiro.me/js/user-badge.js?timestamp=1755505188';
    } else if (!url.startsWith('http')) {
      url = 'https://masiro.me/${url.replaceFirst(RegExp(r'^/+'), '')}';
    }
    if (_badgeScriptUrl != url) {
      final script = await MasiroApi.fetchBadgeScript(url);
      _badgeDefinitions = _parseBadgeDefinitions(script);
      _badgeScriptUrl = url;
    }
    return {
      for (final id in requested)
        if (_badgeDefinitions[id] != null) id: _badgeDefinitions[id]!,
    };
  }

  Map<int, UserCenterBadgeDefinition> _parseBadgeDefinitions(String script) {
    final result = <int, UserCenterBadgeDefinition>{};
    final entries = RegExp(r'^\s*(\d+):\s*\{', multiLine: true).allMatches(script).toList();
    for (var index = 0; index < entries.length; index++) {
      final entry = entries[index];
      final id = int.tryParse(entry.group(1) ?? '');
      if (id == null) {
        continue;
      }
      final start = entry.end;
      final end = index + 1 < entries.length
          ? entries[index + 1].start
          : script.length;
      final block = script.substring(start, end);
      final name = _jsField(block, 'name');
      final texture = _jsField(block, 'texture');
      final baseColor = _jsField(block, 'baseColor');
      if (name == null || texture == null) {
        continue;
      }
      result[id] = UserCenterBadgeDefinition(
        id: id,
        name: name,
        texture: texture,
        baseColor: baseColor ?? '',
      );
    }
    return result;
  }

  String? _jsField(String block, String field) {
    final match = RegExp(
      "$field\\s*:\\s*([\"'])(.*?)\\1",
      dotAll: true,
    ).firstMatch(block);
    final value = match?.group(2);
    if (value == null) {
      return null;
    }
    return value
        .replaceAll(r'\"', '"')
        .replaceAll(r"\'", "'");
  }

  /// 消息中心页面的 CSRF token（系统消息/回复分页要用）。
  Future<String> getNoticeCsrfToken({Dio? dio}) async {
    final html = await MasiroApi.fetchNoticeCenterHtml(isSys: 2, dio: dio);
    final token = parseNoticeCsrfToken(html);
    if (token.isEmpty) {
      throw StateError('无法读取消息中心，可能登录已失效');
    }
    return token;
  }

  /// 首页/消息页都会用到的关注小说列表。首轮打开消息页时按关注小说
  /// 逐本补回章节历史，之后只同步新增。
  Future<List<NoticeItem>> getNovelNotices({
    required int userId,
    bool backfillHistory = false,
    Dio? dio,
  }) async {
    Map<String, dynamic> json = const {};
    var apiLoaded = false;
    try {
      json = await MasiroApi.getNovelUpdateList(dio: dio);
      apiLoaded = true;
    } catch (_) {
      // 接口失败时使用页面/本地缓存兜底
    }
    final collections = parseNovelCollections(json);
    final rawCollections = json['collections'] is List
        ? (json['collections'] as List).length
        : 0;
    var favoritesLoaded = false;
    final needsFavorites = backfillHistory ||
        (apiLoaded &&
            (collections.length < rawCollections ||
                collections.values.any((title) => title.isEmpty)));
    if (needsFavorites) {
      try {
        final favoriteTitles = await _loadFavoriteCollectionTitles(dio: dio);
        _mergeCollectionTitles(collections, favoriteTitles);
        favoritesLoaded = true;
      } catch (_) {}
    }
    final liveItems = parseNovelUpdateList(
      json,
      collectionTitles: collections,
    );
    if (apiLoaded) {
      getIt<Logger>().i(
        'novelUpdateList items=${liveItems.length} '
        'updates=${json['novelUpdateList'] is List ? (json['novelUpdateList'] as List).length : '-'} '
        'collectionsJson=$rawCollections parsedCollections=${collections.length} '
        'favoritesLoaded=$favoritesLoaded',
      );
    }

    final store = NovelNoticeStore.instance;
    final cache = List<NoticeItem>.from(await store.load(userId));
    final byId = <String, NoticeItem>{for (final item in cache) item.id: item};
    final backfilled = await store.loadBackfilledNovelIds(userId);
    final seenAt = PreferencesRepository().novelNoticeSeenAtForUser(userId);
    var cacheChanged = false;

    var pageItems = const <NoticeItem>[];
    String? pageHtml;
    try {
      pageHtml = await MasiroApi.fetchNoticeCenterHtml(isSys: 2, dio: dio);
      pageItems = parseNoticePageNovelUpdates(pageHtml);
    } catch (_) {
      // 页面只负责补服务端渲染的首条，请求失败不影响接口/缓存。
    }
    if (!apiLoaded && pageItems.isEmpty && cache.isEmpty) {
      if (pageHtml != null && parseNoticeCsrfToken(pageHtml).isEmpty) {
        throw StateError('无法读取消息中心，可能登录已失效');
      }
      throw StateError('无法读取消息中心');
    }

    void addItem(NoticeItem item, {bool historical = false}) {
      final existing = byId[item.id];
      if (existing != null) {
        final updated = existing.copyWith(
          content: item.content,
          novelTitle: item.novelTitle,
        );
        if (updated.content != existing.content ||
            updated.novelTitle != existing.novelTitle) {
          final index = cache.indexOf(existing);
          if (index >= 0) {
            cache[index] = updated;
            byId[item.id] = updated;
            cacheChanged = true;
          }
        }
        return;
      }
      final bool read;
      if (historical) {
        read = seenAt == null ||
            item.createdAt == null ||
            !item.createdAt!.isAfter(seenAt);
      } else {
        read = seenAt != null &&
            (item.createdAt == null || !item.createdAt!.isAfter(seenAt));
      }
      final added = item.copyWith(isRead: read);
      cache.add(added);
      byId[item.id] = added;
      cacheChanged = true;
    }

    for (final item in liveItems) {
      addItem(item);
    }
    for (final item in pageItems) {
      addItem(item);
    }

    if (backfillHistory) {
      var pending =
          collections.keys.where((id) => !backfilled.contains(id)).toList();
      if (pending.isNotEmpty && !favoritesLoaded) {
        // 标题解析不完整时，用收藏列表兜底补齐；两者通常就是同一批关注小说。
        try {
          final favoriteTitles = await _loadFavoriteCollectionTitles(dio: dio);
          _mergeCollectionTitles(collections, favoriteTitles);
          pending =
              collections.keys.where((id) => !backfilled.contains(id)).toList();
        } catch (_) {}
      }
      if (pending.isNotEmpty) {
        getIt<Logger>().i(
          'novel notice backfill start pending=${pending.length} '
          'collections=${collections.length}',
        );
        const batchSize = 4;
        var markerChanged = false;
        for (var start = 0; start < pending.length; start += batchSize) {
          final end = start + batchSize > pending.length
              ? pending.length
              : start + batchSize;
          final batch = pending.sublist(start, end);
          final results = await Future.wait<
              ({int novelId, NovelDetailResponse? response})>(
            batch.map((novelId) async {
              try {
                return (
                  novelId: novelId,
                  response: await MasiroApi.getNovelDetail(novelId),
                );
              } catch (_) {
                return (
                  novelId: novelId,
                  response: null,
                );
              }
            }),
          );
          var batchChanged = false;
          for (final result in results) {
            final response = result.response;
            if (response == null) {
              continue;
            }
            final novelId = result.novelId;
            var novelTitle = (collections[novelId] ?? '').trim();
            if (novelTitle.isEmpty) {
              novelTitle = response.header.title.trim();
            }
            if (novelTitle.isEmpty) {
              novelTitle = '小说 $novelId';
            }
            for (final chapter in response.chapters) {
              final id = '${chapter.id}';
              if (byId.containsKey(id)) {
                continue;
              }
              final createdAt = chapter.episodeUpdateTime;
              final chapterTitle =
                  decodeHtmlEntities(chapter.title).trim();
              final content = chapterTitle.isEmpty
                  ? '您关注的小说《$novelTitle》已更新。'
                  : '您关注的小说《$novelTitle》已更新，最新话：$chapterTitle';
              final item = NoticeItem(
                id: id,
                tab: NoticeTab.novelUpdate,
                title: '您关注的小说已更新',
                content: content,
                createdAt: createdAt,
                avatar: '',
                userName: '',
                userId: 0,
                targetUrl: '/admin/novelReading?cid=${chapter.id}',
                contextText: '',
                novelId: novelId,
                novelTitle: novelTitle,
                isRead: seenAt == null || !createdAt.isAfter(seenAt),
              );
              cache.add(item);
              byId[id] = item;
              batchChanged = true;
            }
            backfilled.add(novelId);
            markerChanged = true;
            batchChanged = true;
          }
          if (batchChanged) {
            await store.save(userId, cache);
            await store.saveBackfilledNovelIds(userId, backfilled);
            cacheChanged = true;
          }
        }
        getIt<Logger>().i(
          'novel notice backfill done backfilled=${backfilled.length} '
          'markerChanged=$markerChanged',
        );
      }
    }

    if (cacheChanged) {
      await store.save(userId, cache);
    }

    final ordered = List<NoticeItem>.from(cache);
    NovelNoticeStore.sortItems(ordered);
    final trimmed = ordered.take(NovelNoticeStore.maxItems).toList();
    final result = <NoticeItem>[];
    final usedIds = <String>{};
    // 消息中心页服务端渲染的第一条固定放在最前面，和网页一致。
    for (final pageItem in pageItems) {
      final stored = byId[pageItem.id];
      if (stored != null && usedIds.add(stored.id)) {
        result.add(stored);
      }
    }
    for (final item in trimmed) {
      if (usedIds.add(item.id)) {
        result.add(item);
      }
    }
    if (result.length > NovelNoticeStore.maxItems) {
      result.removeRange(NovelNoticeStore.maxItems, result.length);
    }
    getIt<Logger>().i(
      'novel notice cache=${cache.length} unread='
      '${cache.where((item) => !item.isRead).length} returned=${result.length}',
    );
    return result;
  }

  void _mergeCollectionTitles(
    Map<int, String> target,
    Map<int, String> source,
  ) {
    for (final entry in source.entries) {
      if ((target[entry.key] ?? '').trim().isEmpty) {
        target[entry.key] = entry.value;
      }
    }
  }

  Future<Map<int, String>> _loadFavoriteCollectionTitles({Dio? dio}) async {
    final result = <int, String>{};
    var page = 1;
    var pages = 1;
    while (page <= pages) {
      final response = await MasiroApi.getPagedNovelCollection(
        page: page,
        collection: 1,
        dio: dio,
      );
      for (final novel in response.novels) {
        result[novel.id] = decodeHtmlEntities(novel.title).trim();
      }
      pages = response.pages;
      page++;
    }
    return result;
  }

  Future<void> markNovelNoticeRead({
    required int userId,
    required String id,
  }) async {
    final store = NovelNoticeStore.instance;
    final items = List<NoticeItem>.from(await store.load(userId));
    final index = items.indexWhere((item) => item.id == id);
    if (index < 0 || items[index].isRead) {
      return;
    }
    items[index] = items[index].copyWith(isRead: true);
    await store.save(userId, items);
  }

  Future<void> markAllNovelNoticesRead({required int userId}) async {
    final store = NovelNoticeStore.instance;
    final items = await store.load(userId);
    if (items.isEmpty) {
      return;
    }
    await store.save(
      userId,
      [for (final item in items) item.copyWith(isRead: true)],
    );
  }

  Future<NoticePage> loadSystemNotices({
    required int page,
    required String csrfToken,
    Dio? dio,
  }) async {
    final json = await MasiroApi.loadMoreSystemNotices(
      page: page,
      csrfToken: csrfToken,
      dio: dio,
    );
    _ensureNoticeSuccess(json);
    return parseSystemNoticePage(json);
  }

  Future<NoticePage> loadReplyNotices({
    required int page,
    required String csrfToken,
    Dio? dio,
  }) async {
    final json = await MasiroApi.loadMoreUserNotices(
      page: page,
      csrfToken: csrfToken,
      dio: dio,
    );
    _ensureNoticeSuccess(json);
    return parseReplyNoticePage(json);
  }

  Future<int> getUnreadNoticeCount({Dio? dio}) async {
    final counts = await getUnreadNoticeBreakdown(dio: dio);
    return counts.system + counts.reply;
  }

  /// 系统消息/回复各自的未读数，供消息中心初始未读状态使用。
  Future<({int system, int reply})> getUnreadNoticeBreakdown({Dio? dio}) async {
    final json = await MasiroApi.getMyNotices(dio: dio);
    if (!_isNoticeSuccess(json)) {
      return (system: 0, reply: 0);
    }
    return parseUnreadNoticeBreakdown(json);
  }

  /// 首页消息入口是否有未读：系统/回复看服务端未读数，
  /// 小说更新在站点端只存在浏览器本地缓存里，这里按账号本地记录。
  Future<bool> hasUnreadNotices({required int userId}) async {
    var serverUnread = 0;
    try {
      final json = await MasiroApi.getMyNotices();
      if (_isNoticeSuccess(json)) {
        serverUnread = parseUnreadNoticeCount(json);
      }
      getIt<Logger>().i(
        'myNotice code=${json['code']} '
        'sysUnread=${json['sys_unread_num']} '
        'replyUnread=${json['notice_unread_num']} '
        'sys=${json['sys'] is List ? (json['sys'] as List).length : '-'} '
        'reply=${json['notice'] is List ? (json['notice'] as List).length : '-'}',
      );
    } catch (_) {}
    getIt<Logger>().i('notice unread: server=$serverUnread userId=$userId');
    if (serverUnread > 0) {
      return true;
    }
    try {
      final items = await getNovelNotices(userId: userId);
      final unread = items.where((item) => !item.isRead).length;
      getIt<Logger>().i(
        'notice unread: novel=${unread > 0} unread=$unread '
        'items=${items.length}',
      );
      return unread > 0;
    } catch (_) {
      return false;
    }
  }

  /// 回复中间页的来源与目标评论（原生评论区定位用）。
  Future<NoticeMiddleInfo?> getNoticeMiddleInfo(int noticeId) async {
    final html = await MasiroApi.fetchNoticeMiddlePage(noticeId);
    final info = parseNoticeMiddleInfo(html);
    getIt<Logger>().i(
      'noticeMiddleInfo notice=$noticeId type=${info.type} '
      'url=${info.url} comment=${info.commentId} top=${info.topCommentId}',
    );
    if (info.url.isEmpty) {
      getIt<Logger>().i(
        'noticeMiddleInfo no-source len=${html.length} '
        '${parseNoticeMiddleDebug(html)}',
      );
      return null;
    }
    return info;
  }

  /// 回复通知点击后的来源小说/章节地址。中间页里没有可识别来源时返回 null。
  Future<String?> getNoticeMiddleSource(int noticeId) async {
    final html = await MasiroApi.fetchNoticeMiddlePage(noticeId);
    final source = parseNoticeMiddleSourceUrl(html);
    getIt<Logger>().i(
      'noticeMiddlePage source notice=$noticeId source=$source',
    );
    if (source.isEmpty) {
      getIt<Logger>().i(
        'noticeMiddlePage no-source len=${html.length} '
        '${parseNoticeMiddleDebug(html)}',
      );
    }
    return source.isEmpty ? null : source;
  }

  bool _isNoticeSuccess(Map<String, dynamic> json) {
    final code = json['code'];
    return code == 1 || code == '1';
  }

  void _ensureNoticeSuccess(Map<String, dynamic> json) {
    if (!_isNoticeSuccess(json)) {
      throw StateError(json['msg']?.toString() ?? '加载消息失败');
    }
  }

  /// 从章节页反查章节所属小说，供站内章节链接打开原生阅读页。
  ///
  /// 正常章节页可匹配目录；付费章节页没有 `#chapters-json`，需要从
  /// `.hint` 的书名链接（novelView?novel_id=）兜底。
  Future<int?> resolveNovelIdForChapter(int chapterId) async {
    final cached = _chapterNovelIds[chapterId];
    if (cached != null) {
      return cached;
    }
    final response = await MasiroApi.getChapterDetail(0, chapterId);
    for (final chapter in response.chapters) {
      if (chapter.id == chapterId) {
        _chapterNovelIds[chapterId] = chapter.novelId;
        return chapter.novelId;
      }
    }
    if (response.chapters.isNotEmpty) {
      final novelId = response.chapters.first.novelId;
      if (novelId > 0) {
        _chapterNovelIds[chapterId] = novelId;
        return novelId;
      }
    }
    final links = parseChapterPageLinks(
      response.rawHtml,
      requestedChapterId: chapterId,
    );
    final novelId = links.novelId;
    if (novelId != null && novelId > 0) {
      _chapterNovelIds[chapterId] = novelId;
      return novelId;
    }
    return null;
  }

  Future<UserCenterProfile> getUserCenter({int? userId}) async {
    final response = await MasiroApi.getUserCenter(userId: userId);
    return userCenterResponseToProfile(response);
  }

  Future<UserCenterPostsPage> loadUserPosts({
    required int userId,
    required int page,
    required String csrfToken,
  }) async {
    final response = await MasiroApi.loadMoreUserPosts(
      userId: userId,
      page: page,
      csrfToken: csrfToken,
    );
    return userPostPageResponseToModel(response);
  }

  Future<List<UserCenterUser>> getUserCenterFollows(int userId) async {
    final response = await MasiroApi.getUserCenterFollows(userId);
    return userCenterUsersResponseToList(response);
  }

  Future<List<UserCenterUser>> getUserCenterFans(int userId) async {
    final response = await MasiroApi.getUserCenterFans(userId);
    return userCenterUsersResponseToList(response);
  }

  Future<UserCenterBooks> getUserCenterBooks(int userId) async {
    final response = await MasiroApi.getUserCenterBooks(userId);
    return userCenterBooksResponseToModel(response);
  }

  Future<UserSettings> getUserSettings() async {
    final response = await MasiroApi.getUserSettings();
    return userSettingsResponseToSettings(response);
  }

  Future<({bool ok, String? url, String? msg})> uploadSiteImage({
    required List<int> bytes,
    required int width,
    required int height,
    required String csrfToken,
    String type = 'apply',
  }) {
    return MasiroApi.uploadSiteImage(
      bytes: bytes,
      width: width,
      height: height,
      csrfToken: csrfToken,
      type: type,
    );
  }

  Future<({bool ok, String? url, String? msg})> uploadUserAvatar({
    required List<int> bytes,
    required int width,
    required int height,
    required String csrfToken,
    String sourceUrl = '',
    String previousUrl = '',
  }) {
    return MasiroApi.uploadUserAvatar(
      bytes: bytes,
      width: width,
      height: height,
      csrfToken: csrfToken,
      sourceUrl: sourceUrl,
      previousUrl: previousUrl,
    );
  }

  /// 提交头像，并在成功后重新读一次设置页确认服务端确实保存了。
  Future<({bool ok, String? msg})> updateUserAvatar({
    required String avatar,
    required String csrfToken,
    required String previousUrl,
  }) async {
    final result = await MasiroApi.updateUserAvatar(
      avatar: avatar,
      csrfToken: csrfToken,
      previousUrl: previousUrl,
    );
    if (!result.ok) {
      return result;
    }
    try {
      final settings = await MasiroApi.getUserSettings();
      if (settings.avatar != avatar) {
        return (ok: false, msg: '头像未保存，请重试');
      }
    } catch (_) {
      return (ok: false, msg: '头像保存结果确认失败，请重试');
    }
    return result;
  }

  Future<PagedData<Comment>> getChapterComments({
    required int chapterId,
    required int page,
    required int pageSize,
  }) async {
    final response = await MasiroApi.getChapterComments(
      chapterId: chapterId,
      page: page,
      pageSize: pageSize,
    );
    return pagedCommentResponseToModel(response, page, pageSize);
  }

  Future<PagedData<Comment>> getNovelComments({
    required int novelId,
    required int page,
    required int pageSize,
  }) async {
    final response = await MasiroApi.getNovelComments(
      novelId: novelId,
      page: page,
      pageSize: pageSize,
    );
    return pagedCommentResponseToModel(response, page, pageSize);
  }
}

import 'dart:async';

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/bloc/global/user/user_event.dart';
import 'package:masiro/bloc/screen/home/home_screen_bloc.dart';
import 'package:masiro/bloc/screen/home/home_screen_event.dart';
import 'package:masiro/bloc/screen/home/home_screen_state.dart';
import 'package:masiro/data/network/home_sections_parser.dart';
import 'package:masiro/data/network/response/recent_updates_response.dart';
import 'package:masiro/data/network/update_checker.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/data/repository/model/search_request.dart';
import 'package:masiro/data/repository/notice_badge_cache_store.dart';
import 'package:masiro/data/repository/novel_blacklist_store.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/profile_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/back_exit_handler.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/home_revisit_notifier.dart';
import 'package:masiro/misc/home_tab_notifier.dart';
import 'package:masiro/misc/masiro_content_link.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/responsive.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/scroll_reset_notifier.dart';
import 'package:masiro/misc/sign_in_notifier.dart';
import 'package:masiro/misc/time_ago.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/screens/home/home_discover_view.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
import 'package:masiro/ui/widgets/novel_action_menu.dart';
import 'package:masiro/ui/widgets/novel_summary_card.dart';
import 'package:masiro/ui/widgets/refreshable_error_view.dart';
import 'package:masiro/ui/widgets/sync_status_icon.dart';
import 'package:url_launcher/url_launcher.dart';

/// 首页：最近更新（翻译/原创）+ 公告 + 小说推荐 + 论坛推荐，横向可滑。
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  /// 本次运行是否已经检查过签到（避免每次回首页都触发）。
  static bool _signInChecked = false;

  /// 全局共享：切换底部 tab 不重建 bloc，避免重复 loading。
  static final _sharedBloc = HomeScreenBloc()..add(HomeScreenRequested());

  TabController? _tabController;

  /// 本次运行中的首页分页标识（切到其它页面再回来时用它恢复）。
  static String? _sessionTabId;
  String _tabId = HomeTabId.translated;
  int _tabIndex = 1;
  List<String> _tabIds = const [];
  bool _hasUnreadNotices = false;
  bool _loadingUnreadNotices = false;
  bool _reloadUnreadAfterCurrent = false;
  final _refreshControllers = <int, EasyRefreshController>{};
  final _scrollControllers = <int, ScrollController>{};
  final _stateRefreshController = EasyRefreshController();
  Timer? _autoRefreshTimer;

  EasyRefreshController _controllerFor(int index) =>
      _refreshControllers.putIfAbsent(index, EasyRefreshController.new);
  ScrollController _scrollFor(int index) =>
      _scrollControllers.putIfAbsent(index, ScrollController.new);

  @override
  void initState() {
    super.initState();
    ScrollResetNotifier.instance.register('home', _onDoubleTap);
    NovelBlacklistStore.instance.addListener(_onBlacklistChanged);
    unawaited(NovelBlacklistStore.instance.ensureLoaded());
    homeRevisit.addListener(_onHomeRevisited);
    homeAccountSwitched.addListener(_onHomeAccountSwitched);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final current = await getIt<UserRepository>().getCurrentUser();
        final loaded = _sharedBloc.state;
        if (loaded is HomeScreenLoadedState &&
            loaded.accountId != current?.userId) {
          if (mounted) {
            await _refreshHome();
          }
        }
      } catch (_) {
        // 首页账号校验失败不阻塞启动。
      }
    });
    unawaited(_loadUnreadNotices());
    // 先让首页把内容拉出来，再在后台跑签到 / 检查更新，避免首屏卡白。
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(const Duration(seconds: 6));
      if (!mounted) {
        return;
      }
      await _autoSignIn();
      if (mounted) {
        await _autoCheckUpdate();
      }
    });
    _autoRefreshTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _autoRefreshIfDue(),
    );
    homeReady = false;
    final prefs = PreferencesRepository();
    // 1) 本次运行内：切到收藏/更多再回来，保持离开时的分页。
    if (prefs.rememberHomeTab && _sessionTabId != null) {
      _tabId = _sessionTabId!;
    } else if (prefs.restoreHomeTabOnLaunch) {
      // 2) 冷启动：由独立开关决定是否恢复上次关闭前的分页。
      _tabId = prefs.homeTabId;
    } else {
      // 未开启「启动时恢复上次分页」时，首页默认展示翻译。
      _tabId = HomeTabId.translated;
    }
  }

  Future<void> _loadUnreadNotices() async {
    if (_loadingUnreadNotices) {
      _reloadUnreadAfterCurrent = true;
      return;
    }
    _loadingUnreadNotices = true;
    try {
      final current = await getIt<UserRepository>().getCurrentUser();
      final userId = current?.userId ?? 0;
      final cached =
          await const NoticeBadgeCacheStore().load(userId);
      if (cached != null && mounted && cached != _hasUnreadNotices) {
        setState(() => _hasUnreadNotices = cached);
      }
      final unread =
          await getIt<MasiroRepository>().hasUnreadNotices(userId: userId);
      if (!mounted) {
        return;
      }
      final after = await getIt<UserRepository>().getCurrentUser();
      if (after?.userId != current?.userId) {
        return;
      }
      await const NoticeBadgeCacheStore().save(userId, unread);
      if (!mounted) {
        return;
      }
      if (_hasUnreadNotices != unread) {
        setState(() => _hasUnreadNotices = unread);
      }
    } catch (_) {
      // 未读数量失败不影响首页。
    } finally {
      _loadingUnreadNotices = false;
      if (_reloadUnreadAfterCurrent) {
        _reloadUnreadAfterCurrent = false;
        unawaited(_loadUnreadNotices());
      }
    }
  }

  void _onHomeAccountSwitched() {
    unawaited(_refreshHome());
  }

  /// 切回首页：按首页刷新频率决定是否重新拉取；公告/推荐板块使用同一频率。
  void _onHomeRevisited() {
    unawaited(_loadUnreadNotices());
    final minutes = PreferencesRepository().homeRefreshMinutes;
    if (minutes < 0) {
      return;
    }
    final loaded = _sharedBloc.state;
    if (loaded is! HomeScreenLoadedState) {
      return;
    }
    final at = loaded.fetchedAt;
    if (minutes == 0 ||
        at == null ||
        DateTime.now().difference(at) >= Duration(minutes: minutes)) {
      _triggerRefresh();
    }
  }

  void _autoRefreshIfDue() {
    if (!mounted) {
      return;
    }
    final minutes = PreferencesRepository().homeRefreshMinutes;
    if (minutes <= 0) {
      return;
    }
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      return;
    }
    final loaded = _sharedBloc.state;
    if (loaded is! HomeScreenLoadedState) {
      return;
    }
    final at = loaded.fetchedAt;
    if (at == null ||
        DateTime.now().difference(at) >= Duration(minutes: minutes)) {
      _triggerRefresh();
    }
  }

  /// 统一的刷新入口：已加载时触发当前 tab 的 EasyRefresh，首次加载/错误页
  /// 触发状态页的 EasyRefresh。这样双击底栏和下拉刷新使用同一套顶部样式。
  void _triggerRefresh() {
    final loaded = _sharedBloc.state is HomeScreenLoadedState;
    final tabController = _tabController;
    if (loaded && tabController != null) {
      if (_tabId == HomeTabId.discover) {
        requestHomeDiscoverRefresh();
        return;
      }
      unawaited(_controllerFor(tabController.index).callRefresh());
      return;
    }
    unawaited(_stateRefreshController.callRefresh());
  }

  Future<void> _refreshHome() async {
    if (!mounted) {
      return;
    }
    await _sharedBloc.refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      return;
    }
    if (PreferencesRepository().homeRefreshMinutes < 0) {
      return;
    }
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      return;
    }
    unawaited(_refreshHome());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabController?.dispose();
    homeRevisit.removeListener(_onHomeRevisited);
    homeAccountSwitched.removeListener(_onHomeAccountSwitched);
    ScrollResetNotifier.instance.unregister('home');
    NovelBlacklistStore.instance.removeListener(_onBlacklistChanged);
    for (final controller in _refreshControllers.values) {
      controller.dispose();
    }
    for (final controller in _scrollControllers.values) {
      controller.dispose();
    }
    _autoRefreshTimer?.cancel();
    _stateRefreshController.dispose();
    super.dispose();
  }

  /// 每天首次打开 App：对所有已登录账号自动签到，并提示结果。
  Future<void> _autoSignIn() async {
    if (_signInChecked) {
      return;
    }
    _signInChecked = true;
    final localizations = context.localizations();
    final prefs = PreferencesRepository();
    if (!prefs.autoSignIn) {
      return;
    }
    // 一天只尝试一次：即使某个账号失败，当天也不再重复请求/提示。
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (prefs.lastAutoSignInDate == today) {
      return;
    }
    // 以「每个账号今天是否已签到」为准，而不是只看日期标记，
    // 否则标记写过一次就再也不会真正签到了。
    if (!await getIt<UserRepository>().needSignInToday()) {
      await prefs.setLastAutoSignInDate(today);
      localizations.alreadySignedIn.toast();
      return;
    }
    await prefs.setLastAutoSignInDate(today);
    try {
      final count = await getIt<UserRepository>().signInAllAccounts();
      if (!mounted) {
        return;
      }
      // 先给用户反馈，再做状态同步；避免后续步骤出错时提示被吞掉。
      count > 0
          ? localizations.autoSignInDone(count).toast()
          : localizations.signInNothingToDo.toast();
      getIt<ProfileRepository>().setNeedsRefresh(true);
      final userBloc = context.read<UserBloc>();
      // 先从库里重读一遍，再补一次签名事件：即使重读拿不到当前用户，
      // 内存里的 currentUser 也会被标记为今天已签到，按钮状态不会错。
      userBloc.add(UserInitialized());
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (count > 0) {
        userBloc.add(UserSignedIn());
      }
      notifySignInFinished();
    } catch (_) {
      // 失败静默，不打扰使用
    }
  }

  /// 每天首次打开时静默检查一次版本更新。
  Future<void> _autoCheckUpdate() async {
    final prefs = PreferencesRepository();
    if (!prefs.autoCheckUpdate) {
      return;
    }
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (prefs.lastUpdateCheckDate == today) {
      return;
    }
    await prefs.setLastUpdateCheckDate(today);
    try {
      final update = await UpdateChecker.check();
      if (update != null && mounted) {
        _showUpdateDialog(update);
      }
    } catch (_) {
      // 静默失败
    }
  }

  void _showUpdateDialog(AppUpdate update) {
    final localizations = context.localizations();
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(localizations.updateAvailable),
        content: Text('${localizations.newVersion}: ${update.version}'),
        actions: [
          TextButton(
            onPressed: () => context.pop(),
            child: Text(localizations.cancel),
          ),
          TextButton(
            onPressed: () {
              context.pop();
              launchUrl(
                Uri.parse(update.downloadUrl),
                mode: LaunchMode.externalApplication,
              );
            },
            child: Text(localizations.download),
          ),
        ],
      ),
    );
  }

  /// 双击首页 tab：当前 tab 不在顶部先回顶部，否则直接刷新。
  /// 首次加载/错误页没有滚动控制器时也直接刷新，不依赖控制器挂载。
  void _onDoubleTap() {
    final tabIndex = _tabController?.index ?? _tabIndex;
    final controller = _scrollFor(tabIndex);
    if (controller.hasClients && controller.offset > 0) {
      controller.animateOrJumpTo(
        context,
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
      return;
    }
    _triggerRefresh();
  }

  bool _isBlockedNovelUrl(String url, NovelBlacklistStore blacklist) {
    final uri = Uri.tryParse(url);
    if (uri == null) {
      return false;
    }
    final id = int.tryParse(
      uri.queryParameters['novel_id'] ?? uri.queryParameters['novelId'] ?? '',
    );
    return id != null && blacklist.contains(id);
  }

  void _onBlacklistChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      child: SafeArea(
        child: BlocProvider<HomeScreenBloc>.value(
          value: _sharedBloc,
          child: BlocBuilder<HomeScreenBloc, HomeScreenState>(
            builder: (context, state) => _buildBody(context, state),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, HomeScreenState state) {
    // 只要有内容渲染出来，就认为首页可用，允许退出。
    if (state is! HomeScreenInitialState) {
      homeReady = true;
    }
    final localizations = context.localizations();

    if (state is HomeScreenInitialState) {
      // 首屏加载时保留标题与搜索入口，和收藏页保持一致。
      return Column(
        children: [
          _buildHeader(context, localizations),
          Expanded(
            child: EasyRefresh(
              controller: _stateRefreshController,
              header: classicHeader(context),
              onRefresh: _refreshHome,
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: SizedBox(
                    width: double.infinity,
                    height: constraints.maxHeight,
                    child: const Center(
                      child: AppLoadingIndicator(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }
    if (state is HomeScreenErrorState) {
      return Column(
        children: [
          _buildHeader(context, localizations),
          Expanded(
            child: RefreshableErrorView(
              controller: _stateRefreshController,
              onRefresh: _refreshHome,
              failure: state.failure,
            ),
          ),
        ],
      );
    }

    final loaded = state as HomeScreenLoadedState;
    final rawSections = loaded.sections;
    final blacklist = NovelBlacklistStore.instance;
    final sections = HomeSections(
      banners: rawSections.banners,
      announcements: rawSections.announcements,
      recommendations: rawSections.recommendations
          .where((item) => !_isBlockedNovelUrl(item.url, blacklist))
          .toList(),
      forums: rawSections.forums,
    );
    final groups = [
      for (final group in loaded.groups)
        group.where((item) => !blacklist.contains(item.novelId)).toList(),
    ];
    final randomItems = loaded.randomItems
        .where((item) => !blacklist.contains(item.novelId))
        .toList();

    final tabIds = <String>[
      HomeTabId.discover,
      HomeTabId.translated,
      HomeTabId.original,
      if (sections.announcements.isNotEmpty) HomeTabId.announcement,
      if (sections.recommendations.isNotEmpty)
        HomeTabId.novelRecommendation,
      if (sections.forums.isNotEmpty) HomeTabId.forumRecommendation,
      if (randomItems.isNotEmpty) HomeTabId.random,
    ];
    final tabs = <String>[
      localizations.discover,
      localizations.translatedWork,
      localizations.originalBook,
      if (sections.announcements.isNotEmpty) localizations.announcement,
      if (sections.recommendations.isNotEmpty) localizations.novelRecommendation,
      if (sections.forums.isNotEmpty) localizations.forumRecommendation,
      if (randomItems.isNotEmpty) localizations.randomRecommendation,
    ];
    _tabIds = tabIds;

    var initialIndex = tabIds.indexOf(_tabId);
    if (initialIndex < 0) {
      initialIndex = tabIds.indexOf(HomeTabId.translated);
    }
    if (initialIndex < 0) {
      initialIndex = 0;
    }
    _tabId = tabIds[initialIndex];
    _tabIndex = initialIndex;

    // 自己管理 TabController：这样滑动切换也能被监听并记忆，
    // 而不是只有点 TabBar 才保存。
    if (_tabController == null || _tabController!.length != tabs.length) {
      _tabController?.dispose();
      final controller = TabController(
        length: tabs.length,
        initialIndex: initialIndex,
        vsync: this,
      );
      controller.addListener(() {
        if (controller.indexIsChanging) {
          return;
        }
        final index = controller.index;
        if (index == _tabIndex) {
          return;
        }
        final nextId = index >= 0 && index < _tabIds.length
            ? _tabIds[index]
            : HomeTabId.translated;
        setState(() {
          _tabIndex = index;
          _tabId = nextId;
        });
        _sessionTabId = nextId;
        currentHomeTabId = nextId;
        currentHomeTabIndex = index;
        unawaited(PreferencesRepository().setHomeTabId(nextId));
      });
      _tabController = controller;
    }

    currentHomeTabId = _tabId;
    currentHomeTabIndex = _tabIndex;
    final tabController = _tabController!;
    final children = <Widget>[];
    var childIndex = 0;
    children.add(
      HomeDiscoverView(
        banners: sections.banners,
        controller: _scrollFor(childIndex),
        headerRefreshController: _controllerFor(childIndex),
      ),
    );
    childIndex++;
    children.add(
      _UpdateGrid(
        items: groups.isEmpty ? const [] : groups[0],
        original: false,
        controller: _scrollFor(childIndex),
        headerRefreshController: _controllerFor(childIndex),
        showTitle: true,
      ),
    );
    childIndex++;
    children.add(
      _UpdateGrid(
        items: groups.length > 1 ? groups[1] : const [],
        original: true,
        controller: _scrollFor(childIndex),
        headerRefreshController: _controllerFor(childIndex),
        showTitle: true,
      ),
    );
    childIndex++;
    if (sections.announcements.isNotEmpty) {
      final index = childIndex++;
      children.add(
        _SectionList(
          controller: _scrollFor(index),
          headerRefreshController: _controllerFor(index),
          children: [
            for (final item in sections.announcements)
              _LinkRow(
                title: ZhConversion.convert(item.title),
                onTap: () async {
                  final announcementId = announcementIdFromUrl(item.url);
                  if (announcementId != null) {
                    await context.push(
                      RoutePath.announcement,
                      extra: {'announcementId': announcementId},
                    );
                    return;
                  }
                  await openMasiroContentLink(context, item.url);
                  if (mounted) {
                    await _refreshHome();
                  }
                },
              ),
            _SeeMoreButton(
              url: 'https://masiro.me/admin/announcementListShow',
              title: localizations.announcement,
              onReturn: () => unawaited(_refreshHome()),
            ),
          ],
        ),
      );
    }
    if (sections.recommendations.isNotEmpty) {
      final index = childIndex++;
      children.add(
        _SectionList(
          controller: _scrollFor(index),
          headerRefreshController: _controllerFor(index),
          children: [
            _RecommendedNovels(
              items: sections.recommendations,
              novels: loaded.recommendedNovels,
              onReturn: () => unawaited(_refreshHome()),
            ),
            _SeeMoreButton(
              url: 'https://masiro.me/admin/novels',
              title: localizations.novelRecommendation,
              onReturn: () => unawaited(_refreshHome()),
            ),
          ],
        ),
      );
    }
    if (sections.forums.isNotEmpty) {
      final index = childIndex++;
      children.add(
        _SectionList(
          controller: _scrollFor(index),
          headerRefreshController: _controllerFor(index),
          children: [
            for (final item in sections.forums)
              _RecommendRow(
                item: item,
                onReturn: () => unawaited(_refreshHome()),
              ),
            _SeeMoreButton(
              url: 'https://masiro.me/admin/forumList?type=2',
              title: localizations.forumRecommendation,
              onReturn: () => unawaited(_refreshHome()),
            ),
          ],
        ),
      );
    }
    if (randomItems.isNotEmpty) {
      final index = childIndex++;
      children.add(
        _UpdateGrid(
          items: randomItems,
          original: false,
          showSeeMore: false,
          showRefresh: true,
          showTitle: true,
          controller: _scrollFor(index),
          headerRefreshController: _controllerFor(index),
        ),
      );
    }
    return Column(
      children: [
        _buildHeader(context, localizations),
        TabBar(
          controller: tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          dividerColor: Colors.transparent,
          tabs: [for (final title in tabs) Tab(text: title)],
        ),
        Expanded(
          child: TabBarView(
            controller: tabController,
            children: children,
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context, AppLocalizations localizations) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            Expanded(
              child: Text(
                localizations.home,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              tooltip: Localizations.localeOf(context)
                      .languageCode
                      .startsWith('zh')
                  ? '消息'
                  : 'Messages',
              onPressed: _openNotices,
              icon: _hasUnreadNotices
                  ? Badge(
                      smallSize: 8,
                      backgroundColor: Theme.of(context).colorScheme.error,
                      child: const Icon(Icons.notifications_none_rounded),
                    )
                  : const Icon(Icons.notifications_none_rounded),
            ),
            const SyncStatusIcon(),
            IconButton(
              tooltip: localizations.history,
              onPressed: () => context.push(RoutePath.history),
              icon: const Icon(Icons.history_rounded),
            ),
            IconButton(
              tooltip: localizations.searchHint,
              onPressed: () => _openSearch(context),
              icon: const Icon(Icons.search_rounded),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openNotices() async {
    await context.push(RoutePath.notices);
    if (!mounted) {
      return;
    }
    unawaited(_loadUnreadNotices());
  }

  Future<void> _openSearch(BuildContext context) async {
    final request = await context.push<SearchRequest>(RoutePath.searchInput);
    if (request == null || !context.mounted) {
      return;
    }
    await context.push(
      RoutePath.search,
      extra: {'keyword': request.keyword, 'filter': request.filter},
    );
  }
}

/// 3 列更新网格。
class _UpdateGrid extends StatelessWidget {
  const _UpdateGrid({
    required this.items,
    required this.original,
    this.headerRefreshController,
    this.showSeeMore = true,
    this.showRefresh = false,
    this.showTitle = false,
    this.controller,
  });

  final ScrollController? controller;
  final EasyRefreshController? headerRefreshController;

  final bool showSeeMore;
  final bool showRefresh;
  final bool showTitle;

  final List<RecentUpdateItem> items;

  /// 该页对应「原创」还是「翻译」，用于「查看更多」的筛选。
  final bool original;

  @override
  Widget build(BuildContext context) {
    return EasyRefresh(
      controller: headerRefreshController,
      header: classicHeader(context),
      onRefresh: () => context.read<HomeScreenBloc>().refresh(),
      child: items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(
                  height: 300,
                  child: Center(
                    child: Text(context.localizations().noContentMessage),
                  ),
                ),
              ],
            )
          : LayoutBuilder(
              builder: (context, constraints) => CustomScrollView(
              controller: controller,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.all(12),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: homeGridColumns(constraints.maxWidth),
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      childAspectRatio: 0.62,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => _UpdateTile(
                        item: items[index],
                        showTitle: showTitle,
                      ),
                      childCount: items.length,
                    ),
                  ),
                ),
                if (showRefresh)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                      child: OutlinedButton.icon(
                        onPressed: () => unawaited(
                          context.read<HomeScreenBloc>().refresh(),
                        ),
                        icon: const Icon(Icons.refresh),
                        label: Text(context.localizations().refresh),
                      ),
                    ),
                  ),
                if (showSeeMore)
                  SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                    child: OutlinedButton(
                      onPressed: () => context.push(
                        RoutePath.search,
                        extra: {
                          'keyword': '',
                          'filter': NovelFilter(original: original),
                        },
                      ),
                      child: Text(context.localizations().seeMore),
                    ),
                  ),
                ),
              ],
            ),
          ),
    );
  }
}

class _UpdateTile extends StatelessWidget {
  const _UpdateTile({required this.item, this.showTitle = false});

  final RecentUpdateItem item;

  /// 为 true 时第一行显示书名，第二行显示最新章节（随机推荐用）。
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => context.push(
        RoutePath.novel,
        extra: {'novelId': item.novelId},
      ),
      onLongPress: () => unawaited(
        showNovelActionMenu(
          context,
          novelId: item.novelId,
          title: item.title,
          coverUrl: item.coverImage,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox.expand(
                child: CachedImage(
                  url: item.coverImage.toUrl(),
                  width: double.infinity,
                  height: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (showTitle) ...[
            Text(
              ZhConversion.convert(item.title),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 2),
            Text(
              ZhConversion.convert(item.chapterContent),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: 2),
            Text(timeAgo(item.updatedAt), style: textTheme.labelSmall),
          ] else ...[
            Text(
              ZhConversion.convert(item.chapterContent),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: 2),
            Text(timeAgo(item.updatedAt), style: textTheme.labelSmall),
          ],
        ],
      ),
    );
  }
}

class _SectionList extends StatelessWidget {
  const _SectionList({
    required this.children,
    this.controller,
    this.headerRefreshController,
  });

  final List<Widget> children;
  final ScrollController? controller;
  final EasyRefreshController? headerRefreshController;

  @override
  Widget build(BuildContext context) {
    return EasyRefresh(
      controller: headerRefreshController,
      header: classicHeader(context),
      onRefresh: () => context.read<HomeScreenBloc>().refresh(),
      child: ListView(
        controller: controller,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: children,
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({required this.title, required this.onTap});

  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(title, style: Theme.of(context).textTheme.bodyMedium),
      ),
    );
  }
}

/// 「小说推荐」：与搜索 / 收藏一致的作品卡片；非作品条目仍按文字行显示。
class _RecommendedNovels extends StatelessWidget {
  const _RecommendedNovels({
    required this.items,
    required this.novels,
    this.onReturn,
  });

  final List<RecommendedItem> items;
  final Map<int, NovelDetailHeader> novels;
  final VoidCallback? onReturn;

  @override
  Widget build(BuildContext context) {
    final cards = <({int id, RecommendedItem item})>[];
    final others = <RecommendedItem>[];
    for (final item in items) {
      final id = novelIdFromUrl(absoluteMasiroUrl(item.url));
      if (id == null) {
        others.add(item);
      } else {
        cards.add((id: id, item: item));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) => GridView.builder(
            shrinkWrap: true,
            primary: false,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: listGridColumns(constraints.maxWidth),
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              mainAxisExtent: 120,
            ),
            itemCount: cards.length,
            itemBuilder: (context, index) {
              final (:id, :item) = cards[index];
              final novel = novels[id];
              return NovelSummaryCard(
                title: item.title,
                coverImage: novel?.coverImg ?? '',
                author: novel?.author,
                brief: item.brief,
                titleMaxLines: 1,
                onTap: () =>
                    context.push(RoutePath.novel, extra: {'novelId': id}),
              );
            },
          ),
        ),
        for (final item in others)
          _RecommendRow(item: item, onReturn: onReturn),
      ],
    );
  }
}

class _RecommendRow extends StatelessWidget {
  const _RecommendRow({required this.item, this.onReturn});

  final RecommendedItem item;
  final VoidCallback? onReturn;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: () async {
        final absolute = item.url.startsWith('http')
            ? item.url
            : 'https://masiro.me${item.url}';
        final uri = Uri.tryParse(absolute);
        if (uri != null &&
            uri.host.endsWith('masiro.me') &&
            uri.path == '/admin/novelView') {
          final novelId = int.tryParse(uri.queryParameters['novel_id'] ?? '');
          if (novelId != null && novelId > 0) {
            await context.push(
              RoutePath.novel,
              extra: {'novelId': novelId},
            );
            return;
          }
        }
        final forumId = forumIdFromUrl(absolute);
        if (forumId != null) {
          await context.push(
            RoutePath.forumDetail,
            extra: {'forumId': forumId},
          );
          return;
        }
        await openMasiroContentLink(context, absolute);
        onReturn?.call();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ZhConversion.convert(item.title),
              style: textTheme.titleSmall,
            ),
            if (item.brief.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  ZhConversion.convert(item.brief),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SeeMoreButton extends StatelessWidget {
  const _SeeMoreButton({
    required this.url,
    required this.title,
    this.onReturn,
  });

  final String url;
  final String title;
  final VoidCallback? onReturn;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: OutlinedButton(
        onPressed: () async {
          if (isAnnouncementListUrl(url)) {
            await context.push(RoutePath.announcements);
            return;
          }
          final uri = Uri.tryParse(url);
          if (uri != null && uri.path == '/admin/forumList') {
            context.go(RoutePath.forum);
            return;
          }
          if (uri != null && uri.path == '/admin/novels') {
            await context.push(
              RoutePath.search,
              extra: {
                'keyword': '',
                'filter': NovelFilter.none,
              },
            );
            return;
          }
          await openMasiroContentLink(context, url);
          onReturn?.call();
        },
        child: Text(context.localizations().seeMore),
      ),
    );
  }
}

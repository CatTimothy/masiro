import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/model/notice_center.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/data/repository/model/ranking_category.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/data/repository/model/shop_kind.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/auth_expired.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/cookie.dart';
import 'package:masiro/misc/debug_tools.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/reader_paper.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/ui/screens/about/about_screen.dart';
import 'package:masiro/ui/screens/about/changelog_screen.dart';
import 'package:masiro/ui/screens/about/usage_guide_screen.dart';
import 'package:masiro/ui/screens/announcement/announcement_detail_screen.dart';
import 'package:masiro/ui/screens/announcement/announcement_list_screen.dart';
import 'package:masiro/ui/screens/cloudflare/cloudflare_verify_screen.dart';
import 'package:masiro/ui/screens/comments/comments_screen.dart';
import 'package:masiro/ui/screens/downloads/download_manager_screen.dart';
import 'package:masiro/ui/screens/downloads/downloaded_novel_screen.dart';
import 'package:masiro/ui/screens/error/error_screen.dart';
import 'package:masiro/ui/screens/favorites/favorites_screen.dart';
import 'package:masiro/ui/screens/favorites/favorites_search_screen.dart';
import 'package:masiro/ui/screens/forum/forum_detail_screen.dart';
import 'package:masiro/ui/screens/forum/forum_list_screen.dart';
import 'package:masiro/ui/screens/forum/forum_post_editor_screen.dart';
import 'package:masiro/ui/screens/forum/forum_post_screen.dart';
import 'package:masiro/ui/screens/gacha/gacha_screen.dart';
import 'package:masiro/ui/screens/history/history_screen.dart';
import 'package:masiro/ui/screens/home/home_screen.dart';
import 'package:masiro/ui/screens/license/license_screen.dart';
import 'package:masiro/ui/screens/licenses/licenses_screen.dart';
import 'package:masiro/ui/screens/login/login_screen.dart';
import 'package:masiro/ui/screens/logs/logs_screen.dart';
import 'package:masiro/ui/screens/more/more_screen.dart';
import 'package:masiro/ui/screens/notice/notice_center_screen.dart';
import 'package:masiro/ui/screens/novel/image_viewer_screen.dart';
import 'package:masiro/ui/screens/novel/novel_screen.dart';
import 'package:masiro/ui/screens/ranking/ranking_screen.dart';
import 'package:masiro/ui/screens/reader/reader_screen.dart';
import 'package:masiro/ui/screens/search/search_input_screen.dart';
import 'package:masiro/ui/screens/search/search_screen.dart';
import 'package:masiro/ui/screens/settings/backup_screen.dart';
import 'package:masiro/ui/screens/settings/blocked_novels_screen.dart';
import 'package:masiro/ui/screens/settings/cache_clean_screen.dart';
import 'package:masiro/ui/screens/settings/notice_push_screen.dart';
import 'package:masiro/ui/screens/settings/reader_settings_screen.dart';
import 'package:masiro/ui/screens/settings/settings_screen.dart';
import 'package:masiro/ui/screens/settings/theme_screen.dart';
import 'package:masiro/ui/screens/settings/tts_settings_screen.dart';
import 'package:masiro/ui/screens/settings/webdav_sync_screen.dart';
import 'package:masiro/ui/screens/sync/sync_logs_screen.dart';
import 'package:masiro/ui/screens/sync/sync_tasks_screen.dart';
import 'package:masiro/ui/screens/user/my_items_screen.dart';
import 'package:masiro/ui/screens/user/my_style_screen.dart';
import 'package:masiro/ui/screens/user/site_form_screen.dart';
import 'package:masiro/ui/screens/user/site_table_screen.dart';
import 'package:masiro/ui/screens/user/user_center_screen.dart';
import 'package:masiro/ui/screens/user/user_settings_screen.dart';
import 'package:masiro/ui/screens/web_view/web_view_screen.dart';
import 'package:masiro/ui/widgets/router_outlet_with_nav_bar.dart';
import 'package:masiro/ui/widgets/sync_failure_host.dart';

class RoutePath {
  static const String home = '/home';
  static const String forum = '/forum';
  static const String forumDetail = '/forum-detail';
  static const String forumPost = '/forum-post';
  static const String forumPostEditor = '/forum-post-editor';
  static const String favorites = '/favorites';
  static const String more = '/more';
  static const String webView = '/web-view';
  static const String cloudflareVerify = '/cloudflare-verify';
  static const String favoritesSearch = '/favorites-search';
  static const String downloads = '/downloads';
  static const String downloadedNovel = '/downloads/novel';
  static const String imageViewer = '/image-viewer';
  static const String history = '/history';
  static const String notices = '/notices';
  static const String announcements = '/announcements';
  static const String announcement = '/announcement';
  static const String settings = '/settings';
  static const String noticePush = '/settings/notifications';
  static const String ttsSettings = '/settings/tts';
  static const String userCenter = '/user';
  static const String userSettings = '/user/settings';
  static const String myItems = '/user/my-items';
  static const String myStyles = '/user/my-styles';
  static const String itemAuction = '/user/item-auction';
  static const String styleAuction = '/user/style-auction';
  static const String authApply = '/user/auth-apply';
  static const String novelApply = '/user/novel-apply';
  static const String forumApply = '/user/forum-apply';
  static const String unsealApply = '/user/unseal-apply';
  static const String myReports = '/user/my-reports';
  static const String siteForm = '/site-form';
  static const String login = '/login';
  static const String novel = '/novel';
  static const String reader = '/reader';
  static const String error = '/error';
  static const String search = '/search';
  static const String searchInput = '/searchInput';
  static const String licenses = '/licenses';
  static const String usageGuide = '/about/usage';
  static const String changelog = '/about/changelog';
  static const String license = '/license';
  static const String about = '/about';
  static const String comments = '/comments';
  static const String logs = '/logs';
  static const String cacheClean = '/settings/cache';
  static const String theme = '/theme';
  static const String readerSettings = '/reader-settings';
  static const String backup = '/backup';
  static const String webDavSync = '/webdav-sync';
  static const String syncTasks = '/sync-tasks';
  static const String syncLogs = '/sync-logs';
  static const String blockedNovels = '/settings/blocked-novels';
  static const String ranking = '/ranking';
  static const String gacha = '/gacha';
  static const String gachaRecords = '/gacha/records';
  static const String wishing = '/wishing';
  static const String wishingRecords = '/wishing/records';
  static const String shop = '/shop';
}

final GlobalKey<NavigatorState> _rootNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'root');

/// Root navigator used for startup-level dialogs such as the update popup.
GlobalKey<NavigatorState> get appRootNavigatorKey => _rootNavigatorKey;

/// 历史页等页面在返回时感知时间线刷新；与 GoRouter 共用同一组 NavigatorObserver。
final RouteObserver<ModalRoute<void>> appRouteObserver =
    RouteObserver<ModalRoute<void>>();
final GlobalKey<NavigatorState> _shellNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'shell');

/// 构建路由表。[initialLocation] 由用户在设置里选择的「初始页面」决定。
GoRouter buildRouter({required String initialLocation}) => GoRouter(
  navigatorKey: _rootNavigatorKey,
  initialLocation: initialLocation,
  // 未知入口（例如系统把 launcher 快捷方式当成 "/"）统一回到首页。
  redirect: (context, state) {
    if (state.uri.path == '/' || state.uri.path.isEmpty) {
      return RoutePath.home;
    }
    return null;
  },
  debugLogDiagnostics: true,
  observers: [FlutterSmartDialog.observer, appRouteObserver],
  errorBuilder: (context, state) => ErrorScreen(message: state.error?.message),
  routes: [
    _applicationShellRoutes,
    GoRoute(
      path: RoutePath.login,
      builder: (context, state) {
        return const LoginScreen();
      },
    ),
    if (isDesktop) ...[
      // 桌面端详情/搜索页放到根导航器：全屏显示，不再嵌在带左栏的外壳里。
      _novelScreenRoute,
      _searchScreenRoute,
    ],
    GoRoute(
      path: RoutePath.reader,
      // 阅读页用淡入 + 纸张色不透明底：避免进入时露出应用主题的米白底色
      pageBuilder: (context, state) {
        final params = state.extra as Map;
        final novelId = params['novelId']!;
        final chapterId = params['chapterId']!;
        // 与「收藏 → 详情页」一致的默认转场动画（进入淡入、返回淡出）。
        return MaterialPage<void>(
          key: state.pageKey,
          // 键盘 insets 每帧变化时，路由会重新走 pageBuilder；
          // 这里用 Host 缓存真实页面 widget，避免整页跟着重建。
          //
          // 页面最底层直接铺当前纸张背景（图片已预热，首帧就能画），
          // 这样进入瞬间看到的就是纸/图本身，不会先黑一帧再出图。
          // 不再用 _PageHost 缓存整棵子树：缓存会让 MediaQuery.removeViewInsets
          // 只构建一次，旋转后阅读页仍然拿到竖屏的 MediaQuery
          //（底部信息栏横屏不避让、字号/动画设置不生效都源于此）。
          // MediaQuery 放在外层每次重算（旋转能拿到新安全区），
          // 重的页面子树放 _PageHost 里缓存（键盘 insets 每帧变化不重建整页）。
          child: Builder(
            builder: (context) {
              final mq = MediaQuery.of(context);
              if (showDebugTools && getIt.isRegistered<Logger>()) {
                getIt<Logger>().i(
                  'route-media: w=${mq.size.width.toStringAsFixed(0)} '
                  'h=${mq.size.height.toStringAsFixed(0)} '
                  'land=${mq.orientation == Orientation.landscape}',
                );
              }
              return MediaQuery.removeViewInsets(
                context: context,
                removeBottom: true,
                child: _PageHost(
                  builder: (context) => Stack(
                    fit: StackFit.expand,
                    children: [
                      // 只保留一层纸张底：ReaderScreen 自己还有一层背景。
                      // 之前路由里套了两层完全相同的 ReaderBackground，进页多建两次图片。
                      ReaderBackground(paper: ReaderPaper.load()),
                      ReaderScreen(
                        novelId: novelId,
                        chapterId: chapterId,
                        novelTitle: params['novelTitle'] as String?,
                        coverUrl: params['coverUrl'] as String?,
                        initialTtsPageIndex: params['ttsPageIndex'] as int?,
                        initialTtsPosition: params['ttsPosition'] as ReadPosition?,
                        resumeTts: params['ttsResume'] == true,
                        openedFromNovel: params['fromNovel'] == true,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    ),
    GoRoute(
      path: RoutePath.changelog,
      builder: (context, state) => const ChangelogScreen(),
    ),
    GoRoute(
      path: RoutePath.licenses,
      builder: (context, state) {
        return const LicensesScreen();
      },
    ),
    GoRoute(
      path: RoutePath.license,
      builder: (context, state) {
        final params = state.extra as Map;
        final name = params['name'];
        final license = params['license'];
        return LicenseScreen(
          name: name,
          license: license,
        );
      },
    ),
    GoRoute(
      path: RoutePath.about,
      builder: (context, state) {
        return const AboutScreen();
      },
    ),
    GoRoute(
      path: RoutePath.usageGuide,
      builder: (context, state) {
        return const UsageGuideScreen();
      },
    ),
    GoRoute(
      path: RoutePath.searchInput,
      builder: (context, state) {
        final extra = state.extra;
        final params = extra is Map ? extra : const {};
        return SearchInputScreen(
          popWithResult: params['popWithResult'] as bool? ?? false,
          editing: params['editing'] as bool? ?? false,
          initialKeyword: params['keyword'] as String? ?? '',
          initialFilter:
              params['filter'] as NovelFilter? ?? NovelFilter.none,
          filterOptions: params['filterOptions'] as NovelFilterOptions?,
        );
      },
    ),
    GoRoute(
      path: RoutePath.ranking,
      builder: (context, state) {
        final query = state.uri.queryParameters;
        final type = query['type'] ?? '';
        final category = RankingCategory.values.firstWhere(
          (item) => item.name == type,
          orElse: () => RankingCategory.novel,
        );
        return RankingScreen(
          category: category,
          initialTab: query['tab'],
        );
      },
    ),
    GoRoute(
      path: RoutePath.gacha,
      builder: (context, state) => GachaScreen(
        initialTab: state.uri.queryParameters['tab'],
      ),
    ),
    GoRoute(
      path: RoutePath.gachaRecords,
      builder: (context, state) => const GachaRecordsScreen(),
    ),
    GoRoute(
      path: RoutePath.wishing,
      builder: (context, state) => const WishingScreen(),
    ),
    GoRoute(
      path: RoutePath.wishingRecords,
      builder: (context, state) => const WishingRecordsScreen(),
    ),
    GoRoute(
      path: RoutePath.shop,
      builder: (context, state) {
        final type = state.uri.queryParameters['type'];
        return ShopScreen(
          kind: type == 'style' ? ShopKind.style : ShopKind.item,
        );
      },
    ),
    GoRoute(
      path: RoutePath.blockedNovels,
      builder: (context, state) => const BlockedNovelsScreen(),
    ),
    GoRoute(
      path: RoutePath.settings,
      builder: (context, state) {
        final extra = state.extra;
        return SettingsScreen(
          showReduceMotion: extra is Map && extra['showReduceMotion'] == true,
        );
      },
    ),
    GoRoute(
      path: RoutePath.noticePush,
      builder: (context, state) {
        return const NoticePushScreen();
      },
    ),
    GoRoute(
      path: RoutePath.ttsSettings,
      builder: (context, state) {
        return const TtsSettingsScreen();
      },
    ),
    GoRoute(
      path: RoutePath.userCenter,
      builder: (context, state) {
        final userId = int.tryParse(
          state.uri.queryParameters['user_id'] ?? '',
        );
        return UserCenterScreen(userId: userId);
      },
    ),
    GoRoute(
      path: RoutePath.userSettings,
      builder: (context, state) => const UserSettingsScreen(),
    ),
    GoRoute(
      path: RoutePath.myItems,
      builder: (context, state) => const MyItemsScreen(),
    ),
    GoRoute(
      path: RoutePath.myStyles,
      builder: (context, state) => const MyStyleScreen(),
    ),
    GoRoute(
      path: RoutePath.itemAuction,
      builder: (context, state) => SiteTableScreen(
        url: 'https://masiro.me/admin/shop',
        title: context.localizations().itemAuction,
        enablePriceEdit: true,
      ),
    ),
    GoRoute(
      path: RoutePath.styleAuction,
      builder: (context, state) => SiteTableScreen(
        url: 'https://masiro.me/admin/styleShop',
        title: context.localizations().styleAuction,
        enablePriceEdit: true,
      ),
    ),
    GoRoute(
      path: RoutePath.authApply,
      builder: (context, state) => SiteTableScreen(
        url: 'https://masiro.me/admin/authApply',
        title: context.localizations().authApply,
      ),
    ),
    GoRoute(
      path: RoutePath.novelApply,
      builder: (context, state) => SiteTableScreen(
        url: 'https://masiro.me/admin/novelApply',
        title: context.localizations().novelApply,
      ),
    ),
    GoRoute(
      path: RoutePath.forumApply,
      builder: (context, state) => SiteTableScreen(
        url: 'https://masiro.me/admin/forumApply',
        title: context.localizations().forumApply,
        createUrlOverride: 'https://masiro.me/admin/forumApply/create',
      ),
    ),
    GoRoute(
      path: RoutePath.unsealApply,
      builder: (context, state) => SiteTableScreen(
        url: 'https://masiro.me/admin/unsealApply',
        title: context.localizations().unsealApply,
      ),
    ),
    GoRoute(
      path: RoutePath.myReports,
      builder: (context, state) => SiteTableScreen(
        url: 'https://masiro.me/admin/tipOff',
        title: context.localizations().myReports,
      ),
    ),
    GoRoute(
      path: RoutePath.siteForm,
      builder: (context, state) {
        final params = state.extra as Map? ?? const {};
        return SiteFormScreen(
          url: params['url'] as String? ?? '',
          title: params['title'] as String? ?? '',
        );
      },
    ),
    GoRoute(
      path: RoutePath.webDavSync,
      builder: (context, state) => const WebDavSyncScreen(),
    ),
    GoRoute(
      path: RoutePath.syncTasks,
      builder: (context, state) => const SyncTasksScreen(),
    ),
    GoRoute(
      path: RoutePath.syncLogs,
      builder: (context, state) => const SyncLogsScreen(),
    ),
    GoRoute(
      path: RoutePath.history,
      builder: (context, state) {
        final extra = state.extra;
        final params = extra is Map ? extra : const {};
        return HistoryScreen(
          initialTab: params['tab'] as int? ?? 0,
          forumOnly: params['forumOnly'] as bool? ?? false,
        );
      },
    ),
    GoRoute(
      path: RoutePath.forumDetail,
      builder: (context, state) {
        final params = state.extra as Map? ?? const {};
        final forumId = int.tryParse('${params['forumId'] ?? ''}') ?? 0;
        return ForumDetailScreen(forumId: forumId);
      },
    ),
    GoRoute(
      path: RoutePath.forumPost,
      builder: (context, state) {
        final params = state.extra as Map? ?? const {};
        final postId = int.tryParse('${params['postId'] ?? ''}') ?? 0;
        return ForumPostScreen(postId: postId);
      },
    ),
    GoRoute(
      path: RoutePath.forumPostEditor,
      builder: (context, state) {
        final params = state.extra as Map? ?? const {};
        return ForumPostEditorScreen(
          forumId: int.tryParse('${params['forumId'] ?? ''}') ?? 0,
          csrfToken: params['csrfToken'] as String? ?? '',
          postId: int.tryParse('${params['postId'] ?? ''}'),
          initialTitle: params['initialTitle'] as String? ?? '',
          initialContent: params['initialContent'] as String? ?? '',
        );
      },
    ),
    GoRoute(
      path: RoutePath.announcements,
      builder: (context, state) => const AnnouncementListScreen(),
    ),
    GoRoute(
      path: RoutePath.announcement,
      builder: (context, state) {
        final params = state.extra as Map? ?? const {};
        final announcementId = int.tryParse(
              '${params['announcementId'] ?? ''}',
            ) ??
            0;
        return AnnouncementDetailScreen(announcementId: announcementId);
      },
    ),
    GoRoute(
      path: RoutePath.notices,
      builder: (context, state) {
        final params = state.extra as Map? ?? const {};
        final raw = params['initialTab'];
        final tab = raw is NoticeTab
            ? raw
            : switch ('$raw') {
                'novelUpdate' => NoticeTab.novelUpdate,
                'system' => NoticeTab.system,
                'reply' => NoticeTab.reply,
                _ => NoticeTab.novelUpdate,
              };
        return NoticeCenterScreen(initialTab: tab);
      },
    ),
    GoRoute(
      path: RoutePath.downloads,
      builder: (context, state) => const DownloadManagerScreen(),
    ),
    GoRoute(
      path: RoutePath.downloadedNovel,
      builder: (context, state) {
        final params = state.extra as Map? ?? const {};
        final novelId = params['novelId'] as int? ?? 0;
        return DownloadedNovelScreen(novelId: novelId);
      },
    ),
    GoRoute(
      path: RoutePath.imageViewer,
      builder: (context, state) {
        final params = state.extra as Map? ?? const {};
        return ImageViewerScreen(url: params['url'] as String? ?? '');
      },
    ),
    GoRoute(
      path: RoutePath.favoritesSearch,
      builder: (context, state) {
        final params = state.extra as Map? ?? const {};
        return FavoritesSearchScreen(
          keyword: params['keyword'] as String? ?? '',
          filter: params['filter'] as NovelFilter? ?? NovelFilter.none,
          filterOptions: params['filterOptions'] as NovelFilterOptions?,
        );
      },
    ),
    GoRoute(
      path: RoutePath.cloudflareVerify,
      builder: (context, state) {
        final params = state.extra as Map? ?? const {};
        return CloudflareVerifyScreen(
          url: params['url'] as String? ?? MasiroUrl.adminUrl,
          staleClearance: params['staleClearance'] as String?,
        );
      },
    ),
    GoRoute(
      path: RoutePath.webView,
      builder: (context, state) {
        final params = state.extra as Map? ?? const {};
        return WebViewScreen(
          url: params['url'] as String? ?? '',
          title: params['title'] as String?,
          scriptAfterLoad: params['script'] as String?,
          popAfterScript: params['popAfterScript'] as bool? ?? false,
          javascriptChannelName: params['channel'] as String?,
          interceptNavigation:
              params['interceptNavigation'] as bool Function(String)?,
          recordHistory: params['recordHistory'] as bool? ?? true,
        );
      },
    ),
    GoRoute(
      path: RoutePath.cacheClean,
      builder: (context, state) => const CacheCleanScreen(),
    ),
    GoRoute(
      path: RoutePath.logs,
      builder: (context, state) {
        return const LogsScreen();
      },
    ),
    GoRoute(
      path: RoutePath.theme,
      builder: (context, state) {
        return const ThemeScreen();
      },
    ),
    GoRoute(
      path: RoutePath.backup,
      builder: (context, state) => const BackupScreen(),
    ),
    GoRoute(
      path: RoutePath.readerSettings,
      builder: (context, state) {
        return const ReaderSettingsScreen();
      },
    ),
    GoRoute(
      path: RoutePath.comments,
      builder: (context, state) {
        final params = state.extra as Map;
        final chapterId = params['chapterId'];
        final novelId = params['novelId'];
        final targetCommentId = params['targetCommentId'] as int?;
        final topCommentId = params['topCommentId'] as int?;
        // 键盘 insets 只影响输入弹窗，不该让整页评论列表重建；
        // 但 MediaQuery 必须每次重算（旋转后安全区才正确）。
        return Builder(
          builder: (context) => MediaQuery.removeViewInsets(
            context: context,
            removeBottom: true,
            child: _PageHost(
              builder: (context) =>
                  CommentsScreen(
                    novelId: novelId,
                    chapterId: chapterId,
                    targetCommentId: targetCommentId,
                    topCommentId: topCommentId,
                  ),
            ),
          ),
        );
      },
    ),
    if (isMobilePhone) ...[
      _novelScreenRoute,
      _searchScreenRoute,
    ],
  ],
);

final _applicationShellRoutes = ShellRoute(
  navigatorKey: _shellNavigatorKey,
  builder: (BuildContext context, GoRouterState state, Widget child) {
    return RouterOutletWithNavBar(child: child);
  },
  routes: <RouteBase>[
    GoRoute(
      path: RoutePath.home,
      builder: (context, state) =>
          const SyncFailureHost(child: HomeScreen()),
      redirect: (context, state) async {
        // 未登录时统一回到登录页，避免首页以游客身份请求出现"未知错误"。
        final cookies = await getCookies();
        if (cookies.isEmpty) {
          markAuthExpired();
        }
        return cookies.isEmpty ? RoutePath.login : null;
      },
    ),
    GoRoute(
      path: RoutePath.forum,
      builder: (context, state) => const ForumListScreen(),
      redirect: (context, state) async {
        final cookies = await getCookies();
        if (cookies.isEmpty) {
          markAuthExpired();
        }
        return cookies.isEmpty ? RoutePath.login : null;
      },
    ),
    GoRoute(
      path: RoutePath.favorites,
      builder: (context, state) {
        final page = int.tryParse(state.uri.queryParameters['page'] ?? '');
        return SyncFailureHost(
          child: FavoritesScreen(initialPage: page ?? 0),
        );
      },
      redirect: (context, _) async {
        final cookies = await getCookies();
        if (cookies.isEmpty) {
          markAuthExpired();
        }
        if (cookies.isEmpty) {
          return RoutePath.login;
        }
        return null;
      },
    ),
    GoRoute(
      path: RoutePath.more,
      builder: (context, state) => const MoreScreen(),
    ),
  ],
);

final _novelScreenRoute = GoRoute(
  path: RoutePath.novel,
  builder: (context, state) {
    final extra = state.extra as Map;
    final novelId = extra['novelId']!;
    // 详情页在评论/阅读页之下，键盘 insets 变化不应该让它重新布局
    // （它上面有封面和一堆富文本，重排一次就是几百毫秒）；
    // MediaQuery 放外层每次重算，页面子树用 _PageHost 缓存。
    return Builder(
      builder: (context) => MediaQuery.removeViewInsets(
        context: context,
        removeBottom: true,
        child: _PageHost(
          builder: (context) => NovelScreen(novelId: novelId),
        ),
      ),
    );
  },
);

final _searchScreenRoute = GoRoute(
  path: RoutePath.search,
  builder: (context, state) {
    final extra = state.extra;
    final params = extra is Map ? extra : const {};
    return SearchScreen(
      initialKeyword: params['keyword'] as String? ?? '',
      initialFilter: params['filter'] as NovelFilter? ?? NovelFilter.none,
      initialTagName: params['tagName'] as String?,
    );
  },
);


/// 页面内容只构建一次：路由因键盘 insets 变化重建时，复用同一个子 widget，
/// Flutter 会跳过整棵子树的构建（这是收起键盘卡顿的根源）。
class _PageHost extends StatefulWidget {
  final WidgetBuilder builder;

  const _PageHost({required this.builder});

  @override
  State<_PageHost> createState() => _PageHostState();
}

class _PageHostState extends State<_PageHost> {
  Widget? _child;

  @override
  Widget build(BuildContext context) {
    return _child ??= widget.builder(context);
  }
}

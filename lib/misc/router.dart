import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/misc/auth_expired.dart';
import 'package:masiro/misc/cookie.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/reader_paper.dart';
import 'package:masiro/ui/screens/about/about_screen.dart';
import 'package:masiro/ui/screens/comments/comments_screen.dart';
import 'package:masiro/ui/screens/error/error_screen.dart';
import 'package:masiro/ui/screens/favorites/favorites_screen.dart';
import 'package:masiro/ui/screens/favorites/favorites_search_screen.dart';
import 'package:masiro/ui/screens/history/history_screen.dart';
import 'package:masiro/ui/screens/home/home_screen.dart';
import 'package:masiro/ui/screens/license/license_screen.dart';
import 'package:masiro/ui/screens/licenses/licenses_screen.dart';
import 'package:masiro/ui/screens/login/login_screen.dart';
import 'package:masiro/ui/screens/logs/logs_screen.dart';
import 'package:masiro/ui/screens/more/more_screen.dart';
import 'package:masiro/ui/screens/novel/image_viewer_screen.dart';
import 'package:masiro/ui/screens/novel/novel_screen.dart';
import 'package:masiro/ui/screens/reader/reader_screen.dart';
import 'package:masiro/ui/screens/search/search_input_screen.dart';
import 'package:masiro/ui/screens/search/search_screen.dart';
import 'package:masiro/ui/screens/settings/backup_screen.dart';
import 'package:masiro/ui/screens/settings/reader_settings_screen.dart';
import 'package:masiro/ui/screens/settings/settings_screen.dart';
import 'package:masiro/ui/screens/settings/theme_screen.dart';
import 'package:masiro/ui/screens/web_view/web_view_screen.dart';
import 'package:masiro/ui/widgets/router_outlet_with_nav_bar.dart';

class RoutePath {
  static const String home = '/home';
  static const String favorites = '/favorites';
  static const String more = '/more';
  static const String webView = '/web-view';
  static const String favoritesSearch = '/favorites-search';
  static const String imageViewer = '/image-viewer';
  static const String history = '/history';
  static const String settings = '/settings';
  static const String login = '/login';
  static const String novel = '/novel';
  static const String reader = '/reader';
  static const String error = '/error';
  static const String search = '/search';
  static const String searchInput = '/searchInput';
  static const String licenses = '/licenses';
  static const String license = '/license';
  static const String about = '/about';
  static const String comments = '/comments';
  static const String logs = '/logs';
  static const String theme = '/theme';
  static const String readerSettings = '/reader-settings';
  static const String backup = '/backup';
}

final GlobalKey<NavigatorState> _rootNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'root');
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
  observers: [FlutterSmartDialog.observer],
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
        return CustomTransitionPage<void>(
          key: state.pageKey,
          // 不铺任何兜底色：先把纸张背景图解码好，再一次性显示阅读页，
          // 这样从详情页到阅读页之间看不到中间色。
          opaque: false,
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          barrierColor: null,
          child: _ReaderEntry(
            novelId: novelId,
            chapterId: chapterId,
          ),
          transitionsBuilder: (context, animation, secondary, child) => child,
        );
      },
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
      path: RoutePath.searchInput,
      builder: (context, state) {
        final extra = state.extra;
        final params = extra is Map ? extra : const {};
        return SearchInputScreen(
          popWithResult: params['popWithResult'] as bool? ?? false,
        );
      },
    ),
    GoRoute(
      path: RoutePath.settings,
      builder: (context, state) {
        return const SettingsScreen();
      },
    ),
    GoRoute(
      path: RoutePath.history,
      builder: (context, state) => const HistoryScreen(),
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
        );
      },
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
        return CommentsScreen(novelId: novelId, chapterId: chapterId);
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
      builder: (context, state) => const HomeScreen(),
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
      path: RoutePath.favorites,
      builder: (context, state) => const FavoritesScreen(),
      redirect: (context, state) async {
        final cookies = await getCookies();
        if (cookies.isEmpty) {
          markAuthExpired();
        }
        if (cookies.isEmpty) {
          return RoutePath.login;
        } else {
          return RoutePath.favorites;
        }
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
    return NovelScreen(novelId: novelId);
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
    );
  },
);


/// 阅读页入口：先显示纸张色，下一帧再挂载真正的阅读页，
/// 避免安卓首帧构建耗时导致露出上一页的米白底色。
class _ReaderEntry extends StatefulWidget {
  final int novelId;
  final int chapterId;

  const _ReaderEntry({required this.novelId, required this.chapterId});

  @override
  State<_ReaderEntry> createState() => _ReaderEntryState();
}

class _ReaderEntryState extends State<_ReaderEntry> {
  var _ready = false;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    // 先抓住 context，避免跨 await 使用 BuildContext
    final precacheContext = context;
    final paper = ReaderPaper.load();
    final ImageProvider<Object>? provider;
    if (paper.mode == ReaderPaperMode.image && paper.imagePath != null) {
      // 顺便把平均色/亮度存下来（取消选中、状态栏等也用它）
      // 与 ReaderBackground 使用相同的解码宽度，否则预加载的是另一份图，
      // 进页第一帧仍然会露出底色。
      final media = MediaQuery.of(precacheContext);
      final decodeWidth =
          (media.size.width * media.devicePixelRatio).round().clamp(480, 2400);
      provider = ResizeImage(
        FileImage(File(paper.imagePath!)),
        width: decodeWidth,
      );
      final stats = await paperImageStats(paper.imagePath!);
      await paper
          .copyWith(imageColor: stats.color, imageIsDark: stats.luminance < 0.45)
          .save();
    } else if (paper.mode == ReaderPaperMode.builtin) {
      final builtin = builtinPaperById(paper.builtin) ?? builtinPapers.first;
      final media = MediaQuery.of(precacheContext);
      final decodeWidth =
          (media.size.width * media.devicePixelRatio).round().clamp(480, 2400);
      provider = ResizeImage(
        AssetImage(builtin.cover),
        width: decodeWidth,
      );
    } else {
      provider = null;
    }
    if (provider != null) {
      // 关键：等背景图真正解码完成再挂载阅读页，首帧就是纸/图本身
      if (!mounted) {
        return;
      }
      // ignore: use_build_context_synchronously
      await precacheImage(provider, precacheContext)
          .catchError((Object _) {});
    }
    if (!mounted) {
      return;
    }
    setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const SizedBox.expand();
    }
    return ReaderScreen(
      novelId: widget.novelId,
      chapterId: widget.chapterId,
    );
  }
}

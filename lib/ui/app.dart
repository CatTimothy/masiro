import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/global/app_locale_cubit.dart';
import 'package:masiro/bloc/global/app_theme_cubit.dart';
import 'package:masiro/bloc/global/eink_page_flash_cubit.dart';
import 'package:masiro/bloc/global/novel_detail_background_cubit.dart';
import 'package:masiro/bloc/global/novel_detail_background_top_cubit.dart';
import 'package:masiro/bloc/global/reduce_motion_cubit.dart';
import 'package:masiro/bloc/global/sync_cubit.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/bloc/global/user/user_event.dart';
import 'package:masiro/data/repository/home_sections_webview.dart';
import 'package:masiro/data/repository/home_widget_service.dart';
import 'package:masiro/data/repository/notice_push_runtime.dart';
import 'package:masiro/data/repository/notice_push_store.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/back_exit_handler.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/debug_tools.dart';
import 'package:masiro/misc/deep_link_handler.dart';
import 'package:masiro/misc/desktop_close_behavior.dart';
import 'package:masiro/misc/home_revisit_notifier.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/reader_font.dart';
import 'package:masiro/misc/reader_paper.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/step_scroll.dart';
import 'package:masiro/misc/tray_icon.dart';
import 'package:masiro/tts/reader_tts_service.dart';
import 'package:masiro/tts/tts_widget_service.dart';
import 'package:masiro/tts/ui/tts_floating_control.dart';
import 'package:masiro/tts/ui/tts_overlay_controller.dart';
import 'package:masiro/ui/widgets/auth_expired_dialog.dart';
import 'package:masiro/ui/widgets/keyboard_navigation.dart';
import 'package:masiro/ui/widgets/long_press_haptic_detector.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

/// 启动后把阅读纸张背景图预热到 Flutter 图片缓存里：
/// 这样真正进阅读页时第一帧就能画出纸/图，不会露出底色。
bool _paperWarmed = false;

void _warmReaderPaper(BuildContext context) {
  if (_paperWarmed) {
    return;
  }
  _paperWarmed = true;
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    final paper = ReaderPaper.load();
    if (!context.mounted) {
      return;
    }
    final media = MediaQuery.of(context);
    final width =
        (media.size.width * media.devicePixelRatio).round().clamp(480, 2400);
    final ImageProvider<Object>? provider;
    switch (paper.mode) {
      case ReaderPaperMode.builtin:
        final builtin = builtinPaperById(paper.builtin) ?? builtinPapers.first;
        provider = ResizeImage(AssetImage(builtin.cover), width: width);
      case ReaderPaperMode.image:
        final path = paper.imagePath;
        provider = path == null
            ? null
            : ResizeImage(FileImage(File(path)), width: width);
      case ReaderPaperMode.theme:
      case ReaderPaperMode.color:
        provider = null;
    }
    if (provider != null) {
      await precacheImage(provider, context).catchError((Object _) {});
      if (getIt.isRegistered<Logger>()) {
        getIt<Logger>().i('reader-paper: warm mode=${paper.mode.name} width=$width');
      }
    }
  });
}

/// 调试用：记录超过 32ms 的慢帧（build/raster 分别多久），
/// 用于定位「收起键盘最后一帧卡 300ms」这类问题。
void _logSlowFrames() {
  if (!showDebugTools) {
    return;
  }
  SchedulerBinding.instance.addTimingsCallback((timings) {
    for (final t in timings) {
      final build = t.buildDuration.inMilliseconds;
      final raster = t.rasterDuration.inMilliseconds;
      final total = t.totalSpan.inMilliseconds;
      // 注释写的是「超过 32ms」的慢帧，之前却是 build/raster >=16 就记；
      // 60fps 下 16ms 的帧被疯狂写入日志（同步文件写）反而制造卡顿。
      // 只记明显慢帧，减少日志量和日志本身的 I/O。
      if (build >= 32 || raster >= 32 || total >= 50) {
        getIt<Logger>().i(
          'frame-slow: build=${build}ms raster=${raster}ms '
          'total=${total}ms',
        );
      }
    }
  });
}

class App extends StatefulWidget {
  /// 由 `main` 按用户偏好的「初始页面」构建后传入。
  final GoRouter router;

  const App({super.key, required this.router});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App>
    with WindowListener, TrayListener, WidgetsBindingObserver {
  StreamSubscription<bool>? _notificationClickSub;
  bool _showTtsBackground = false;
  bool _closePromptOpen = false;
  bool _exiting = false;

  void _syncTtsBackgroundOverlay() {
    final show = ReaderTtsService.instance.isActive &&
        TtsOverlayController.mode.value == TtsOverlayMode.background;
    if (show == _showTtsBackground || !mounted) return;
    setState(() => _showTtsBackground = show);
  }

  void _onNotificationClicked(bool clicked) {
    if (!clicked) return;
    final tts = ReaderTtsService.instance;
    final novelId = tts.activeNovelId;
    final chapterId = tts.activeChapterId;
    if (!tts.isActive || novelId == null || chapterId == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.router.go(
        RoutePath.reader,
        extra: <String, Object?>{
          'novelId': novelId,
          'chapterId': chapterId,
          'novelTitle': tts.activeBookTitle,
          'coverUrl': tts.activeCoverUrl,
          'ttsPageIndex': tts.currentTtsPageIndex,
        },
      );
    });
  }
  @override
  void initState() {
    _logSlowFrames();
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    windowManager.addListener(this);
    trayManager.addListener(this);
    if (isDesktop) unawaited(windowManager.setPreventClose(true));
    _setForeground(true);
    _notificationClickSub =
        AudioService.notificationClicked.listen(_onNotificationClicked);
    ReaderTtsService.instance.addListener(_syncTtsBackgroundOverlay);
    TtsOverlayController.mode.addListener(_syncTtsBackgroundOverlay);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncTtsBackgroundOverlay();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _setForeground(state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      // 桌面小组件只在 App 不可见时被看到；在离开前立刻刷新一次，并把
      // 封面逐张发布，避免鸿蒙在后台冻结后卡片停在无封面快照。
      HomeWidgetService.instance.scheduleUpdate(delay: Duration.zero);
    }
  }

  void _setForeground(bool value) {
    NoticePushRuntime.instance.setForeground(value);
    unawaited(
      SharedPreferences.getInstance().then(
        (prefs) => prefs.setBool(
          NoticePushRuntimeFlag.appForegroundKey,
          value,
        ),
      ),
    );
    if (value) {
      HomeWidgetService.instance.scheduleUpdate();
    }
  }

  @override
  void dispose() {
    _notificationClickSub?.cancel();
    ReaderTtsService.instance.removeListener(_syncTtsBackgroundOverlay);
    TtsOverlayController.mode.removeListener(_syncTtsBackgroundOverlay);
    WidgetsBinding.instance.removeObserver(this);
    windowManager.removeListener(this);
    trayManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowClose() {
    if (_exiting) return;
    unawaited(_handleCloseRequest());
  }

  Future<void> _handleCloseRequest() async {
    if (_closePromptOpen || _exiting) return;
    final remembered = await DesktopCloseBehavior.loadRemembered();
    if (!mounted) return;
    if (remembered != null) {
      await _performCloseAction(remembered);
      return;
    }
    _closePromptOpen = true;
    final dialogContext = appRootNavigatorKey.currentContext;
    if (dialogContext == null || !dialogContext.mounted) {
      _closePromptOpen = false;
      await _performCloseAction(DesktopCloseAction.minimize);
      return;
    }
    final choice = await showDialog<_CloseChoice>(
      context: dialogContext,
      builder: (dialogContext) => _CloseBehaviorDialog(),
    );
    _closePromptOpen = false;
    if (choice == null || !mounted) return;
    if (choice.remember) {
      await DesktopCloseBehavior.remember(choice.action);
    }
    await _performCloseAction(choice.action);
  }

  Future<void> _performCloseAction(DesktopCloseAction action) async {
    if (action == DesktopCloseAction.minimize) {
      await _hideWindow();
      return;
    }
    await _exitApp();
  }

  Future<void> _exitApp() async {
    if (_exiting) return;
    _exiting = true;
    await windowManager.setPreventClose(false);
    await windowManager.close();
  }

  Future<void> _hideWindow() async {
    await windowManager.hide();
    await updateTrayMenu(windowVisible: false);
  }

  @override
  void onTrayIconMouseDown() {
    if (Platform.isWindows) {
      // Windows 习惯：左键显示/恢复窗口，右键才弹出菜单。
      showDesktopWindow();
      return;
    }
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case MenuItemKey.show:
        showDesktopWindow();
      case MenuItemKey.hide:
        _hideWindow();
      case MenuItemKey.history:
        unawaited(_openTrayTarget('masiro://history'));
      case MenuItemKey.favorites:
        unawaited(_openTrayTarget('masiro://favorites'));
      case MenuItemKey.signIn:
        unawaited(_openTrayTarget('masiro://signin'));
      case MenuItemKey.resumeTts:
        unawaited(TtsWidgetService.instance.handleCommand('resume'));
      case MenuItemKey.settings:
        unawaited(_openTraySettings());
      case MenuItemKey.exit:
        unawaited(_exitApp());
    }
  }

  Future<void> _openTrayTarget(String link) async {
    await showDesktopWindow();
    await handleMasiroDeepLink(link);
  }

  /// Esc / Alt+←：关闭弹窗或返回上一页；在其它分页时回首页，不会退出应用。
  Future<void> _onKeyboardBack() async {
    final router = widget.router;
    final root = appRootNavigatorKey.currentState;
    if (root != null && root.canPop()) {
      await root.maybePop();
      return;
    }
    // 先问当前页（例如多选中按返回是退出多选）。
    if (await router.routerDelegate.popRoute()) {
      return;
    }
    if (_currentTab() > 0) {
      router.go(RoutePath.home);
    }
  }

  /// 顺序与导航列表一致。
  static const _tabs = [
    RoutePath.home,
    RoutePath.forum,
    RoutePath.favorites,
    RoutePath.more,
  ];

  /// 不在任何分页时为 -1。
  int _currentTab() => _tabs.indexOf(
        widget.router.routerDelegate.currentConfiguration.uri.path,
      );

  void _selectTab(int index) {
    if (index == _currentTab()) {
      return;
    }
    widget.router.go(_tabs[index]);
    if (index == 0) {
      notifyHomeRevisited();
    }
  }

  Future<void> _openTraySettings() async {
    await showDesktopWindow();
    final router = appRouter;
    if (router == null) return;
    router.go(RoutePath.more);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (appRouter == null) return;
    await appRouter!.push(RoutePath.settings);
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<SyncCubit>(
          create: (context) => SyncCubit(),
        ),
        BlocProvider<AppThemeCubit>(
          create: (context) => AppThemeCubit(),
        ),
        BlocProvider<UserBloc>(
          create: (context) => UserBloc()..add(UserInitialized()),
        ),
        BlocProvider<AppLocaleCubit>(
          create: (context) => AppLocaleCubit(),
        ),
        BlocProvider<ReduceMotionCubit>(
          create: (context) => ReduceMotionCubit(),
        ),
        BlocProvider<NovelDetailBackgroundCubit>(
          create: (context) => NovelDetailBackgroundCubit(),
        ),
        BlocProvider<NovelDetailBackgroundTopCubit>(
          create: (context) => NovelDetailBackgroundTopCubit(),
        ),
        BlocProvider<EinkPageFlashCubit>(
          create: (context) => EinkPageFlashCubit(),
        ),
      ],
      child: BlocBuilder<AppLocaleCubit, AppLanguage>(
        builder: (context, language) => BlocBuilder<AppThemeCubit, AppThemeData>(
        builder: (context, appThemeData) {
          final themeMode = appThemeData.themeMode;
          final themeColor = appThemeData.themeColor;
          final reduceMotion = context.watch<ReduceMotionCubit>().state;
          final pageTransitionsTheme =
              pageTransitionsThemeFor(reduceMotion: reduceMotion);

          return ValueListenableBuilder<String?>(
            valueListenable: uiFontFamilyNotifier,
            builder: (context, _, __) => MaterialApp.router(
            title: appName,
            locale: language.locale,
            themeMode: themeMode,
            // 让 AppBar 不要覆盖我们设置的透明系统栏样式，
            // 否则底部手势条区域会变成一条纯色块。
            theme: ThemeData(
              useMaterial3: true,
              fontFamily: activeUiFontFamily,
              pageTransitionsTheme: pageTransitionsTheme,
              colorScheme: ColorScheme.fromSeed(
                seedColor: Color(themeColor),
                brightness: Brightness.light,
              ),
            ),
            darkTheme: ThemeData(
              useMaterial3: true,
              fontFamily: activeUiFontFamily,
              pageTransitionsTheme: pageTransitionsTheme,
              colorScheme: ColorScheme.fromSeed(
                seedColor: Color(themeColor),
                brightness: Brightness.dark,
              ),
            ),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: widget.router,
            scrollBehavior: const StepScrollBehavior(),
            // 系统栏底色透明 + 图标亮度跟随主题：
            // 之前把 systemOverlayStyle 写死成常量，浅色主题下也是浅色图标
            // （Android 10 上就是白底白字）。这里按当前主题动态计算。
            builder: (context, child) {
              final isDark = Theme.of(context).brightness == Brightness.dark;
              final overlay = SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
                systemNavigationBarDividerColor: Colors.transparent,
                systemStatusBarContrastEnforced: false,
                systemNavigationBarContrastEnforced: false,
                statusBarIconBrightness:
                    isDark ? Brightness.light : Brightness.dark,
                statusBarBrightness:
                    isDark ? Brightness.dark : Brightness.light,
                systemNavigationBarIconBrightness:
                    isDark ? Brightness.light : Brightness.dark,
              );
              _warmReaderPaper(context);
              // 应用内「无动画模式」合并进 MediaQuery，
              // 下游统一用 MediaQuery.disableAnimationsOf 判断。
              final media = MediaQuery.of(context);
              return MediaQuery(
                data: media.copyWith(
                  disableAnimations: reduceMotion || media.disableAnimations,
                ),
                child: AnnotatedRegion<SystemUiOverlayStyle>(
                  value: overlay,
                  child: LongPressHapticDetector(
                    child: AuthExpiredWatcher(
                      child: FlutterSmartDialog.init()(
                        context,
                        KeyboardNavigation(
                          onBack: () => unawaited(_onKeyboardBack()),
                          onSelectTab: _selectTab,
                          currentTab: _currentTab,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              child ?? const SizedBox.shrink(),
                              HomeSectionsWebView.instance.buildHost(context),
                              if (_showTtsBackground)
                                const Positioned.fill(
                                  child: TtsFloatingControl(
                                    backgroundOnly: true,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          );
        },
      ),
      ),
    );
  }
}


class _CloseChoice {
  const _CloseChoice(this.action, this.remember);
  final DesktopCloseAction action;
  final bool remember;
}

class _CloseBehaviorDialog extends StatefulWidget {
  @override
  State<_CloseBehaviorDialog> createState() => _CloseBehaviorDialogState();
}

class _CloseBehaviorDialogState extends State<_CloseBehaviorDialog> {
  bool _remember = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('关闭真白萌'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('请选择关闭窗口时的操作。'),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _remember,
            onChanged: (value) => setState(() => _remember = value ?? false),
            title: const Text('记住我的选择'),
            controlAffinity: ListTileControlAffinity.leading,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(
            _CloseChoice(DesktopCloseAction.minimize, _remember),
          ),
          child: const Text('最小化到托盘'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(
            _CloseChoice(DesktopCloseAction.exit, _remember),
          ),
          child: const Text('退出程序'),
        ),
      ],
    );
  }
}

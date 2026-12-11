import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/app_locale_cubit.dart';
import 'package:masiro/bloc/global/app_theme_cubit.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/bloc/global/user/user_event.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/ui/widgets/auth_expired_dialog.dart';
import 'package:masiro/misc/tray_icon.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

class App extends StatefulWidget {
  /// 由 `main` 按用户偏好的「初始页面」构建后传入。
  final GoRouter router;

  const App({super.key, required this.router});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WindowListener, TrayListener {
  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    trayManager.addListener(this);
  }

  @override
  void onWindowClose() {
    windowManager.hide();
  }

  @override
  void onTrayIconMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case MenuItemKey.show:
        windowManager.show();
      case MenuItemKey.hide:
        windowManager.hide();
      case MenuItemKey.exit:
        windowManager.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<AppThemeCubit>(
          create: (context) => AppThemeCubit(),
        ),
        BlocProvider<UserBloc>(
          create: (context) => UserBloc()..add(UserInitialized()),
        ),
        BlocProvider<AppLocaleCubit>(
          create: (context) => AppLocaleCubit(),
        ),
      ],
      child: BlocBuilder<AppLocaleCubit, AppLanguage>(
        builder: (context, language) => BlocBuilder<AppThemeCubit, AppThemeData>(
        builder: (context, appThemeData) {
          final themeMode = appThemeData.themeMode;
          final themeColor = appThemeData.themeColor;

          return MaterialApp.router(
            title: appName,
            // 登录过期时弹一次底部提示（与签到提示同款）
            builder: (context, child) =>
                AuthExpiredWatcher(child: child ?? const SizedBox.shrink()),
            locale: language.locale,
            themeMode: themeMode,
            // 让 AppBar 不要覆盖我们设置的透明系统栏样式，
            // 否则底部手势条区域会变成一条纯色块。
            theme: ThemeData(
              useMaterial3: true,
              colorScheme: ColorScheme.fromSeed(
                seedColor: Color(themeColor),
                brightness: Brightness.light,
              ),
            ),
            darkTheme: ThemeData(
              useMaterial3: true,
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
              return AnnotatedRegion<SystemUiOverlayStyle>(
                value: overlay,
                child: FlutterSmartDialog.init()(context, child),
              );
            },
          );
        },
      ),
      ),
    );
  }
}

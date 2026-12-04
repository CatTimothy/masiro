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
import 'package:masiro/misc/tray_icon.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

/// 统一的系统栏样式：底部手势条区域透明，页面内容可以延伸到那里，
/// 否则会出现一条与页面背景不同的纯色块。
const _overlayStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarDividerColor: Colors.transparent,
  systemStatusBarContrastEnforced: false,
  systemNavigationBarContrastEnforced: false,
);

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
            locale: language.locale,
            themeMode: themeMode,
            // 让 AppBar 不要覆盖我们设置的透明系统栏样式，
            // 否则底部手势条区域会变成一条纯色块。
            theme: ThemeData(
              appBarTheme: const AppBarTheme(systemOverlayStyle: _overlayStyle),
              useMaterial3: true,
              colorScheme: ColorScheme.fromSeed(
                seedColor: Color(themeColor),
                brightness: Brightness.light,
              ),
            ),
            darkTheme: ThemeData(
              appBarTheme: const AppBarTheme(systemOverlayStyle: _overlayStyle),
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
            builder: FlutterSmartDialog.init(),
          );
        },
      ),
      ),
    );
  }
}

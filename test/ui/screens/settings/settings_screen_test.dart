import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/bloc/global/app_locale_cubit.dart';
import 'package:masiro/bloc/global/eink_page_flash_cubit.dart';
import 'package:masiro/bloc/global/novel_detail_background_cubit.dart';
import 'package:masiro/bloc/global/novel_detail_background_top_cubit.dart';
import 'package:masiro/bloc/global/reduce_motion_cubit.dart';
import 'package:masiro/data/database/dao/user_dao.dart';
import 'package:masiro/data/database/entity/user_entity.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/ui/screens/settings/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 屏蔽列表按当前账号读取；这里固定为未登录。
class _SignedOutUserDao extends UserDao {
  @override
  Future<UserEntity?> getCurrentUser() async => null;
}

void main() {
  testWidgets('设置按分类排序，点标题可收起', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
    getIt.registerSingleton<UserDao>(_SignedOutUserDao());
    addTearDown(getIt.reset);
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => ReduceMotionCubit()),
          BlocProvider(create: (_) => NovelDetailBackgroundCubit()),
          BlocProvider(create: (_) => NovelDetailBackgroundTopCubit()),
          BlocProvider(create: (_) => EinkPageFlashCubit()),
          BlocProvider(create: (_) => AppLocaleCubit()),
        ],
        child: const MaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tops = [
      for (final title in [
        '外观与语言',
        '主题',
        '阅读',
        '阅读设置',
        '屏蔽列表',
        '首页与导航',
        '链接',
        '账号与通知',
        '数据与维护',
        '日志',
      ])
        tester.getTopLeft(find.text(title)).dy,
    ];
    expect(tops, [...tops]..sort());

    await tester.tap(find.text('数据与维护'));
    await tester.pumpAndSettle();
    expect(find.text('日志'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

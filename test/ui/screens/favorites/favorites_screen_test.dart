import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/global/sync_cubit.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/bloc/global/user/user_event.dart';
import 'package:masiro/bloc/global/user/user_state.dart';
import 'package:masiro/data/database/dao/user_dao.dart';
import 'package:masiro/data/repository/favorites_repository.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/favorites_order.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/model/user.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/ui/screens/favorites/favorites_screen.dart';
import 'package:masiro/ui/widgets/cached_content_notice.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _offline = DioException.connectionError(
  requestOptions: RequestOptions(),
  reason: 'offline',
);

class _FakeFavorites implements FavoritesRepository {
  bool online = false;

  final _novels = [
    for (var id = 1; id <= 3; id++)
      Novel.fromCacheJson({
        'id': id,
        'title': '书$id',
        'tags': id.isOdd ? '7,百合,$id,7' : '5,异世界,$id,5',
        'words': id,
      }),
  ];

  @override
  bool get needsRefresh => false;

  @override
  Future<List<Novel>?> loadCachedFavorites() async => _novels;

  @override
  Future<bool> revalidateFavorites() async =>
      online ? false : throw _offline;

  @override
  Future<List<Novel>> refreshFavorites() async =>
      online ? _novels : throw _offline;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeMasiro implements MasiroRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeUserDao implements UserDao {
  @override
  Future<Never?> getCurrentUser() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SignedOutUsers implements UserRepository {
  @override
  Future<User?> getCurrentUser() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeUserBloc extends Bloc<UserEvent, UserState> implements UserBloc {
  _FakeUserBloc() : super(const UserState());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSyncCubit extends Cubit<SyncViewState> implements SyncCubit {
  _FakeSyncCubit() : super(SyncViewState.initial());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  tearDown(getIt.reset);

  testWidgets('断网时提示并可重试；排序、已读与标签在同一个面板', (tester) async {
    SharedPreferences.setMockInitialValues({'favorites_view': 'list'});
    await PreferencesRepository.init();
    await PreferencesRepository().setFavoritesView(FavoritesView.list);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => Directory.systemTemp.path,
    );
    final favorites = _FakeFavorites();
    getIt
      ..registerSingleton<Logger>(Logger(level: Level.off))
      ..registerSingleton<FavoritesRepository>(favorites)
      ..registerSingleton<MasiroRepository>(_FakeMasiro())
      ..registerSingleton<UserDao>(_FakeUserDao())
      ..registerSingleton<UserRepository>(_SignedOutUsers());
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final userBloc = _FakeUserBloc();
    addTearDown(userBloc.close);
    final syncCubit = _FakeSyncCubit();
    addTearDown(syncCubit.close);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MultiBlocProvider(
          providers: [
            BlocProvider<UserBloc>.value(value: userBloc),
            BlocProvider<SyncCubit>.value(value: syncCubit),
          ],
          child: const FavoritesScreen(),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    expect(find.byType(CachedContentNotice), findsOneWidget);
    expect(find.text('网络连接失败，请检查网络后重试'), findsOneWidget);
    expect(find.text('书1'), findsOneWidget);

    // 点标签切换有动画；无动画模式下，下一帧就到位。
    PageController pages() =>
        tester.widget<PageView>(find.byType(PageView)).controller!;
    await tester.tap(find.text('论坛收藏'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(pages().page, allOf(greaterThan(0), lessThan(1)));
    await settle();
    expect(pages().page, 1);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pump();
    await tester.tap(find.text('小说收藏'));
    await tester.pump();
    expect(pages().page, 0);
    tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
    await settle();

    // 只有第二行这一个筛选按钮。
    await tester.tap(find.byIcon(Icons.filter_list_rounded));
    await settle();
    expect(find.widgetWithText(ChoiceChip, '没读过'), findsOneWidget);
    // 当前的排序已选中。
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '按阅读记录'))
          .selected,
      isTrue,
    );
    for (final chip in [
      find.widgetWithText(ChoiceChip, '没读过'),
      find.widgetWithText(ChoiceChip, '按字数'),
      find.widgetWithText(FilterChip, '百合'),
    ]) {
      await tester.ensureVisible(chip);
      await tester.pump();
      await tester.tap(chip);
      await tester.pump();
    }
    await tester.tap(find.text('确认'));
    await settle();
    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.text('书2'), findsNothing);
    expect(
      tester.getTopLeft(find.text('书3')).dy,
      lessThan(tester.getTopLeft(find.text('书1')).dy),
    );
    expect(PreferencesRepository().favoritesSort, FavoritesSort.words);
    expect(find.widgetWithText(InputChip, '没读过'), findsOneWidget);
    expect(find.widgetWithText(InputChip, '按字数'), findsNothing);

    // 重置只清条件，排序保留。
    await tester.tap(find.text('重置'));
    await settle();
    expect(find.text('书2'), findsOneWidget);
    expect(PreferencesRepository().favoritesSort, FavoritesSort.words);

    favorites.online = true;
    await tester.tap(find.text('重试'));
    await settle();
    await settle();
    expect(find.byType(CachedContentNotice), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('多选后分享：每本一行标题和链接，桌面复制到剪贴板', (tester) async {
    SharedPreferences.setMockInitialValues({'favorites_view': 'list'});
    await PreferencesRepository.init();
    await PreferencesRepository().setFavoritesView(FavoritesView.list);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => Directory.systemTemp.path,
    );
    final favorites = _FakeFavorites();
    getIt
      ..registerSingleton<Logger>(Logger(level: Level.off))
      ..registerSingleton<FavoritesRepository>(favorites)
      ..registerSingleton<MasiroRepository>(_FakeMasiro())
      ..registerSingleton<UserDao>(_FakeUserDao())
      ..registerSingleton<UserRepository>(_SignedOutUsers());
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final userBloc = _FakeUserBloc();
    addTearDown(userBloc.close);
    final syncCubit = _FakeSyncCubit();
    addTearDown(syncCubit.close);
    await tester.pumpWidget(
      MaterialApp(
        builder: FlutterSmartDialog.init(),
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MultiBlocProvider(
          providers: [
            BlocProvider<UserBloc>.value(value: userBloc),
            BlocProvider<SyncCubit>.value(value: syncCubit),
          ],
          child: const FavoritesScreen(),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await settle();
    await tester.longPress(find.text('书3'));
    await settle();
    await tester.tap(find.text('书1'));
    await settle();
    await tester.tap(find.byIcon(Icons.share_outlined));
    await settle();
    expect(
      copied!.split('\n'),
      unorderedEquals([
        '书1 https://masi.ro/n1',
        '书3 https://masi.ro/n3',
      ]),
    );
    await tester.pump(const Duration(seconds: 3));
    // 分享后保留选中，可以接着做别的操作。
    expect(find.byIcon(Icons.share_outlined), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
}

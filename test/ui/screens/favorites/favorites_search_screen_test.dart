import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/favorites_repository.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/data/repository/model/user.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/ui/screens/favorites/favorites_search_screen.dart';
import 'package:masiro/ui/screens/search/search_filter_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFavorites implements FavoritesRepository {
  final keywords = <String>[];

  @override
  Future<List<Novel>> searchFavorites(String keyword) async {
    keywords.add(keyword);
    return [
      for (final (id, tags) in [
        (1, '7,百合,1,7'),
        (2, '7,百合,2,7,11,校园,2,11'),
        (3, '11,校园,3,11'),
      ])
        Novel.fromCacheJson({'id': id, 'title': '书$id', 'tags': tags}),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SignedOutUsers implements UserRepository {
  @override
  Future<User?> getCurrentUser() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  tearDown(getIt.reset);

  testWidgets('收藏搜索在本机筛选，并用与搜索相同的面板修改', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
    final favorites = _FakeFavorites();
    getIt
      ..registerSingleton<Logger>(Logger(level: Level.off))
      ..registerSingleton<FavoritesRepository>(favorites)
      ..registerSingleton<UserRepository>(_SignedOutUsers());
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: FavoritesSearchScreen(
          keyword: '书',
          filter: NovelFilter(tags: {'7'}),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('书1'), findsOneWidget);
    expect(find.text('书2'), findsOneWidget);
    expect(find.text('书3'), findsNothing);
    expect(find.text('百合'), findsOneWidget);

    // 没有注册 MasiroRepository：面板若去站点取选项就会抛错。
    await tester.tap(find.byIcon(Icons.filter_list_off_rounded));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(SearchFilterSheet), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, '已完结'), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(FilterChip, '校园'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilterChip, '校园'));
    await tester.pump();
    await tester.tap(find.text('确认'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('书1'), findsNothing);
    expect(find.text('书2'), findsOneWidget);
    // 改筛选不重新请求。
    expect(favorites.keywords, ['书']);
    expect(tester.takeException(), isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/data/repository/model/search_request.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/screens/search/search_input_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  SearchRequest? result;
  Object? searchExtra;

  Future<void> pump(WidgetTester tester, SearchInputScreen screen) async {
    result = null;
    searchExtra = null;
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => TextButton(
            onPressed: () async =>
                result = await context.push<SearchRequest>('/input'),
            child: const Text('open'),
          ),
        ),
        GoRoute(path: '/input', builder: (_, __) => screen),
        GoRoute(
          path: RoutePath.search,
          builder: (_, state) {
            searchExtra = state.extra;
            return const Text('results');
          },
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp.router(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('空关键词也能搜索', (tester) async {
    await pump(tester, const SearchInputScreen());
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('results'), findsOneWidget);
    expect((searchExtra! as Map)['keyword'], '');
  });

  testWidgets('从结果页修改条件：带入原条件，提交后交还原页面', (tester) async {
    const filter = NovelFilter(original: true);
    await pump(
      tester,
      const SearchInputScreen(
        editing: true,
        initialKeyword: '轮回',
        initialFilter: filter,
      ),
    );
    expect(find.text('轮回'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '异世界');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(result, const SearchRequest(keyword: '异世界', filter: filter));
    expect(find.text('open'), findsOneWidget);
    expect(find.text('results'), findsNothing);
  });
}

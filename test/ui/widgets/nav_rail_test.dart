import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/bloc/global/user/user_event.dart';
import 'package:masiro/bloc/global/user/user_state.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/widgets/nav_bar.dart';

class _FakeUserBloc extends Bloc<UserEvent, UserState> implements UserBloc {
  _FakeUserBloc() : super(const UserState());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<void> pump(
    WidgetTester tester,
    double height, {
    double textScale = 1,
  }) async {
    tester.view
      ..physicalSize = Size(1000, height)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      BlocProvider<UserBloc>(
        create: (_) => _FakeUserBloc(),
        child: MaterialApp.router(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery.withClampedTextScaling(
            minScaleFactor: textScale,
            maxScaleFactor: textScale,
            child: child!,
          ),
          routerConfig: GoRouter(
            initialLocation: RoutePath.home,
            routes: [
              GoRoute(
                path: RoutePath.home,
                builder: (_, __) => const Scaffold(
                  body: Row(children: [NavBar(), Spacer()]),
                ),
              ),
              GoRoute(
                path: RoutePath.more,
                builder: (_, __) => const Scaffold(
                  body: Row(children: [NavBar(), Text('更多页')]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('放得下时导航栏显示站点功能，点击弹出菜单', (tester) async {
    await pump(tester, 800);
    expect(find.text('扭蛋'), findsOneWidget);
    await tester.tap(find.text('排行榜'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('小说排行'), findsOneWidget);
  });

  testWidgets('太矮时不显示；任何高度和字号都不溢出', (tester) async {
    await pump(tester, 500);
    expect(find.text('扭蛋'), findsNothing);
    // 刚好达到显示条件的高度。
    await pump(tester, 544);
    expect(find.text('扭蛋'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await pump(tester, 640, textScale: 2);
    expect(find.text('扭蛋'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('「更多」排在最下面，点击进更多页并选中', (tester) async {
    for (final height in [800.0, 500.0]) {
      await pump(tester, height);
      final more = tester.getTopLeft(find.text('更多')).dy;
      for (final label in ['收藏', if (height == 800) '扭蛋']) {
        expect(more, greaterThan(tester.getTopLeft(find.text(label)).dy));
      }
      await tester.tap(find.text('更多'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.text('更多页'), findsOneWidget);
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.selectedIndex, rail.destinations.length - 1);
      await tester.pumpWidget(const SizedBox());
    }
  });
}

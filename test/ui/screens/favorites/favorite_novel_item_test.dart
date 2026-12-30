import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/favorites_order.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/ui/screens/favorites/favorite_novel_item.dart';

void main() {
  const novel = Novel(
    id: 1,
    title: '一个相当长的书名用来检查会不会超出格子边界',
    brief: '',
    rank: 0,
    coverImg: '',
    author: '作者',
    lastUpdated: '第十话',
    lastUpdatedTime: '2026-12-30',
    lvLimit: 0,
  );

  Future<void> pump(
    WidgetTester tester,
    FavoritesView view, {
    bool selecting = false,
    bool selected = false,
    double scale = 1,
    VoidCallback? onTap,
    VoidCallback? onLongPress,
  }) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Material(
          child: MediaQuery(
            data: MediaQueryData(
              size: const Size(360, 640),
              textScaler: TextScaler.linear(scale),
            ),
            child: Builder(
              builder: (context) => GridView(
                gridDelegate: favoritesGridDelegate(
                  view,
                  360,
                  MediaQuery.textScalerOf(context),
                ),
                children: [
                  FavoriteNovelItem(
                    novel: novel,
                    view: view,
                    selecting: selecting,
                    selected: selected,
                    onTap: onTap ?? () {},
                    onLongPress: onLongPress ?? () {},
                    onRemove: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  for (final view in FavoritesView.values) {
    testWidgets('${view.name}：显示书名、长按进入多选、选中有勾选', (tester) async {
      var longPressed = 0;
      await pump(tester, view, onLongPress: () => longPressed++);
      expect(find.text(novel.title), findsOneWidget);
      expect(find.byIcon(Icons.radio_button_unchecked_rounded), findsNothing);
      await tester.longPress(find.text(novel.title));
      expect(longPressed, 1);

      await pump(tester, view, selecting: true);
      expect(
        find.byIcon(Icons.radio_button_unchecked_rounded),
        findsOneWidget,
      );
      final mask = find.byKey(const ValueKey('selected-mask'));
      expect(mask, findsNothing);
      var tapped = 0;
      await pump(
        tester,
        view,
        selecting: true,
        selected: true,
        onTap: () => tapped++,
      );
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(mask, findsOneWidget);
      // 遮罩不挡点击，可以再点一次取消选择。
      await tester.tapAt(tester.getCenter(find.byType(FavoriteNovelItem)));
      expect(tapped, 1);
      // 多选时不显示单本取消收藏，避免误触。
      expect(find.byIcon(Icons.bookmark), findsNothing);
    });
  }

  for (final view in [FavoritesView.list, FavoritesView.grid]) {
    testWidgets('${view.name}：系统字体放大也不溢出', (tester) async {
      await pump(tester, view, scale: 1.6);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('grid：封面、书名与边缘之间有间距', (tester) async {
    await pump(tester, FavoritesView.grid);
    final item = tester.getRect(find.byType(FavoriteNovelItem));
    final cover = tester.getRect(
      find.descendant(
        of: find.byType(FavoriteNovelItem),
        matching: find.byType(ClipRRect),
      ),
    );
    final title = tester.getRect(find.text(novel.title));
    expect(cover.left - item.left, 6);
    expect(cover.top - item.top, 6);
    expect(title.top - cover.bottom, 8);
    expect(item.bottom - title.bottom, 6);
  });

  testWidgets('list：书名与更新信息在同一行，宽屏也不分栏', (tester) async {
    await pump(tester, FavoritesView.list);
    final title = tester.getRect(find.text(novel.title));
    final details = tester.getRect(find.textContaining('第十话'));
    expect(title.center.dy, closeTo(details.center.dy, 1));
    expect(title.height, lessThan(30));
    expect(details.left, greaterThan(title.right));

    final delegate = favoritesGridDelegate(
      FavoritesView.list,
      1600,
      TextScaler.noScaling,
    ) as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 1);
  });
}

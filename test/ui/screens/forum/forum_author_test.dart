import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/screens/forum/forum_widgets.dart';

void main() {
  Future<void> pump(WidgetTester tester, int userId) => tester.pumpWidget(
        MaterialApp.router(
          routerConfig: GoRouter(
            routes: [
              GoRoute(
                path: '/',
                builder: (_, __) => Scaffold(
                  body: ForumAuthor(
                    userId: userId,
                    name: '作者',
                    avatar: '',
                    avatarSize: 36,
                  ),
                ),
              ),
              GoRoute(
                path: RoutePath.userCenter,
                builder: (_, state) =>
                    Text('用户${state.uri.queryParameters['user_id']}'),
              ),
            ],
          ),
        ),
      );

  testWidgets('点头像或名字进入个人主页', (tester) async {
    await pump(tester, 7);
    await tester.tap(find.text('作者'));
    await tester.pumpAndSettle();
    expect(find.text('用户7'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await pump(tester, 8);
    await tester.tap(find.byIcon(Icons.account_circle_outlined));
    await tester.pumpAndSettle();
    expect(find.text('用户8'), findsOneWidget);
  });

  testWidgets('没有 uid 时不可点', (tester) async {
    await pump(tester, 0);
    expect(find.byType(InkWell), findsNothing);
  });
}

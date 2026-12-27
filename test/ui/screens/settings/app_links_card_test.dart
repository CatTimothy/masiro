import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/ui/screens/settings/app_links_card.dart';

void main() {
  testWidgets('点击打开系统设置，返回后更新状态', (tester) async {
    var enabled = false;
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.qingnovel.masiro/files'),
      (call) async {
        calls.add(call.method);
        return call.method == 'appLinksEnabled' ? enabled : true;
      },
    );
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: AppLinksCard()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('未开启'), findsOneWidget);

    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();
    expect(calls, contains('openAppLinksSettings'));

    enabled = true;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('已开启'), findsOneWidget);
  });
}

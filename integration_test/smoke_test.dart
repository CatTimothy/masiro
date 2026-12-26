import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:masiro/data/repository/notice_notification_service.dart';
import 'package:masiro/main.dart' as app;

/// 冒烟测试：只验证应用能启动并进入首屏（未登录时是登录页），
/// 不依赖网络与真实账号，适合在 CI 模拟器里跑。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('应用可以启动并进入登录页', (tester) async {
    await app.main();

    // 启动过程中有异步初始化与 WebView，使用固定 pump 而不是 pumpAndSettle，
    // 避免加载动画导致 settle 永远等不到。
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }

    // 不依赖语言：确认已经渲染出 Scaffold（首屏/登录页都满足）。
    expect(find.byType(Scaffold), findsWidgets);

    // 通知插件必须在 Android 上能成功初始化；默认图标资源名写错时这里会抛异常。
    await NoticeNotificationService.instance.initialize();
  });
}

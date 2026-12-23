import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/ohos_background_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('鸿蒙后台保护设置默认全部关闭', () async {
    const store = OhosBackgroundSettingsStore();
    final settings = await store.load();
    expect(settings.download, isFalse);
    expect(settings.location, isFalse);
    expect(settings.pip, isFalse);
    expect(settings.notification, isFalse);
  });

  test('下载与定位互斥，画中画和常驻通知可叠加保存', () async {
    const store = OhosBackgroundSettingsStore();
    await store.save(
      const OhosBackgroundSettings(
        download: true,
        location: true,
        pip: true,
        notification: true,
      ),
    );
    final loaded = await store.load();
    expect(loaded.download, isTrue);
    expect(loaded.location, isFalse);
    expect(loaded.pip, isTrue);
    expect(loaded.notification, isTrue);

    await store.save(
      const OhosBackgroundSettings(
        download: false,
        location: true,
        pip: false,
        notification: true,
      ),
    );
    final next = await store.load();
    expect(next.download, isFalse);
    expect(next.location, isTrue);
    expect(next.pip, isFalse);
    expect(next.notification, isTrue);
  });
}

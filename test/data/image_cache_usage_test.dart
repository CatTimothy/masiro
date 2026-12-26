import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/image_cache_usage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('图片使用时记录 URL 并按时间清理', () async {
    SharedPreferences.setMockInitialValues({});
    await ImageCacheUsageTracker.clear();
    const url = 'https://masiro.me/images/a.webp';
    ImageCacheUsageTracker.touch(url);
    final usage = await ImageCacheUsageTracker.snapshot();
    expect(usage[url], isNotNull);

    final before = DateTime.now().add(const Duration(minutes: 1));
    final removed = await ImageCacheUsageTracker.removeOlderThan(before);
    expect(removed, 1);
    final after = await ImageCacheUsageTracker.snapshot();
    expect(after.containsKey(url), isFalse);
  });
}

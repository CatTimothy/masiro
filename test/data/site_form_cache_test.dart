import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/site_form_cache.dart';
import 'package:masiro/data/sync/sync_types.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('站点表单缓存按账号和 URL 读写', () async {
    SharedPreferences.setMockInitialValues({});
    const store = SiteFormCacheStore();
    const url = 'https://masiro.me/admin/readingConfig/1/edit';
    const html = '<form action="/admin/readingConfig/45421"></form>';
    await store.save(7, url, html);
    expect(await store.load(7, url), html);
    expect(await store.load(8, url), isNull);

    const secondUrl = 'https://masiro.me/admin/novelApply/create';
    await store.save(7, secondUrl, '<form>second</form>');
    expect(await store.load(7, url), html);
    expect(await store.load(7, secondUrl), '<form>second</form>');
  });

  test('站点表单缓存不参与 WebDAV 同步', () {
    expect(isDeviceLocalPreferenceKey('site_form_cache_v1_7'), isTrue);
    expect(syncCategoryForPreferenceKey('site_form_cache_v1_7'), isNull);
  });
}

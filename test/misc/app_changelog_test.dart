import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/misc/app_changelog.dart';
import 'package:masiro/misc/app_version.dart';

void main() {
  test('current version has bundled update notes for all locales', () {
    final zh = changelogForVersion(appVersion, const Locale('zh'));
    final zhHant = changelogForVersion(
      appVersion,
      const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    );
    final en = changelogForVersion(appVersion, const Locale('en'));
    expect(zh, isNotEmpty);
    expect(zhHant, isNotEmpty);
    expect(en, isNotEmpty);
    expect(zh.length, en.length);
    expect(zh.length, zhHant.length);
    expect(zh.length, greaterThan(10));
  });

  test('missing version uses fallback without network', () {
    final notes = changelogForVersion('0.0.0', const Locale('en'));
    expect(notes, isNotEmpty);
  });
}

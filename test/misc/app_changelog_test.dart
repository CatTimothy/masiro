import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/misc/app_changelog.dart';
import 'package:masiro/misc/app_version.dart';

void main() {
  test('current version has bundled update notes', () {
    final zh = changelogForVersion(appVersion, const Locale('zh'));
    final en = changelogForVersion(appVersion, const Locale('en'));
    expect(zh, isNotEmpty);
    expect(en, isNotEmpty);
  });

  test('missing version uses fallback without network', () {
    final notes = changelogForVersion('0.0.0', const Locale('en'));
    expect(notes, isNotEmpty);
  });
}

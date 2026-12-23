import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/sync_l10n.dart';

void main() {
  test('已取消的同步任务阶段使用本地化文案', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('zh'));
    expect(syncTaskPhaseLabel(l10n, 'canceled'), l10n.syncTaskStatusCanceled);
  });
}

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/sync/sync_events.dart';

/// 界面语言。`system` 表示跟随系统，其余为强制指定。
enum AppLanguage {
  system('system'),
  simplifiedChinese('zh'),
  traditionalChinese('zh_Hant'),
  english('en');

  const AppLanguage(this.code);

  /// 持久化用的编码。
  final String code;

  /// 传给 `MaterialApp.locale`；null 表示跟随系统。
  Locale? get locale {
    return switch (this) {
      AppLanguage.system => null,
      AppLanguage.simplifiedChinese => const Locale('zh'),
      AppLanguage.traditionalChinese => const Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hant',
          countryCode: 'TW',
        ),
      AppLanguage.english => const Locale('en'),
    };
  }

  static AppLanguage fromCode(String? code) {
    return AppLanguage.values.firstWhere(
      (language) => language.code == code,
      orElse: () => AppLanguage.system,
    );
  }
}

/// 全局语言状态。切换后立刻生效（无需重启）。
class AppLocaleCubit extends Cubit<AppLanguage> {
  StreamSubscription<int>? _appliedSubscription;

  AppLocaleCubit() : super(AppLanguage.system) {
    _initialize();
    _appliedSubscription = SyncEvents.instance.applied.listen((_) {
      unawaited(_initialize());
    });
  }

  @override
  Future<void> close() async {
    await _appliedSubscription?.cancel();
    return super.close();
  }

  Future<void> _initialize() async {
    emit(AppLanguage.fromCode(PreferencesRepository().language));
  }

  Future<void> setLanguage(AppLanguage language) async {
    await PreferencesRepository().setLanguage(language.code);
    emit(language);
  }
}

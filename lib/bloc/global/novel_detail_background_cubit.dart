import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/sync/sync_events.dart';

/// 小说详情页顶部封面背景开关。切换或 WebDAV 应用设置后立即生效。
class NovelDetailBackgroundCubit extends Cubit<bool> {
  final _prefs = PreferencesRepository();
  StreamSubscription<int>? _appliedSubscription;

  NovelDetailBackgroundCubit()
      : super(PreferencesRepository().novelDetailCoverBackground) {
    _appliedSubscription = SyncEvents.instance.applied.listen((_) {
      final value = _prefs.novelDetailCoverBackground;
      if (value != state) {
        emit(value);
      }
    });
  }

  Future<void> setEnabled(bool value) async {
    await _prefs.setNovelDetailCoverBackground(value);
    emit(value);
  }

  @override
  Future<void> close() async {
    await _appliedSubscription?.cancel();
    return super.close();
  }
}

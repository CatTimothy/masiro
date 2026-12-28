import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/sync/sync_events.dart';

/// 「详情页封面背景延伸到顶栏」开关。仅作为背景开关的附加项生效。
class NovelDetailBackgroundTopCubit extends Cubit<bool> {
  final _prefs = PreferencesRepository();
  StreamSubscription<int>? _appliedSubscription;

  NovelDetailBackgroundTopCubit()
      : super(PreferencesRepository().novelDetailBackgroundTop) {
    _appliedSubscription = SyncEvents.instance.applied.listen((_) {
      final value = _prefs.novelDetailBackgroundTop;
      if (value != state) {
        emit(value);
      }
    });
  }

  Future<void> setEnabled(bool value) async {
    await _prefs.setNovelDetailBackgroundTop(value);
    emit(value);
  }

  @override
  Future<void> close() async {
    await _appliedSubscription?.cancel();
    return super.close();
  }
}

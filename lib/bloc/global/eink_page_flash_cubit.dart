import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/data/repository/preferences_repository.dart';

/// 电子书翻页闪烁开关。设备本地设置，不跟随 WebDAV 同步。
class EinkPageFlashCubit extends Cubit<bool> {
  final _prefs = PreferencesRepository();

  EinkPageFlashCubit()
      : super(PreferencesRepository().einkPageFlash);

  Future<void> setEnabled(bool value) async {
    await _prefs.setEinkPageFlash(value);
    emit(value);
  }
}

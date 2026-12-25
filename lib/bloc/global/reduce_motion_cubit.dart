import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/data/repository/preferences_repository.dart';

/// 全局「无动画模式」开关。切换后立刻生效（无需重启）。
class ReduceMotionCubit extends Cubit<bool> {
  final _prefs = PreferencesRepository();

  ReduceMotionCubit() : super(PreferencesRepository().reduceMotion);

  Future<void> setReduceMotion(bool value) async {
    await _prefs.setReduceMotion(value);
    emit(value);
  }
}

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/data/repository/preferences_repository.dart';

/// 全局「无动画模式」开关。切换后立刻生效（无需重启）。
class ReduceMotionCubit extends Cubit<bool> {
  final _prefs = PreferencesRepository();

  ReduceMotionCubit() : super(PreferencesRepository().reduceMotion);

  /// 打开时顺带把上下滚动改成左右翻页（从左往右）；之后仍可手动改回。
  Future<void> setReduceMotion(bool value) async {
    if (value &&
        !ReaderDirection.fromName(_prefs.readerDirection).isHorizontal) {
      await _prefs.setReaderDirection(ReaderDirection.horizontalLtr.name);
    }
    await _prefs.setReduceMotion(value);
    emit(value);
  }
}

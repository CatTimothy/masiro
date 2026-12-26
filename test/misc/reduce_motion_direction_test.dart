import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/bloc/global/reduce_motion_cubit.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late PreferencesRepository prefs;

  setUp(() async {
    // 偏好只初始化一次，之后的用例用 setter 还原初始值。
    SharedPreferences.setMockInitialValues({});
    await PreferencesRepository.init();
    prefs = PreferencesRepository();
  });

  test('没设置过方向时：默认上下滚动，无动画模式下默认左右翻页', () async {
    expect(prefs.readerDirection, 'vertical');
    await prefs.setReduceMotion(true);
    expect(prefs.readerDirection, 'horizontalLtr');
    await prefs.setReduceMotion(false);
  });

  test('打开无动画模式把上下滚动改成左右翻页（从左往右）', () async {
    await prefs.setReaderDirection('vertical');
    final cubit = ReduceMotionCubit();
    await cubit.setReduceMotion(true);
    expect(prefs.readerDirection, 'horizontalLtr');
    // 关闭时不改动用户的方向。
    await cubit.setReduceMotion(false);
    expect(prefs.readerDirection, 'horizontalLtr');
    await cubit.close();
  });

  test('已经是从右往左翻页时保持不变', () async {
    await prefs.setReaderDirection('horizontalRtl');
    final cubit = ReduceMotionCubit();
    await cubit.setReduceMotion(true);
    expect(prefs.readerDirection, 'horizontalRtl');
    await cubit.close();
  });
}

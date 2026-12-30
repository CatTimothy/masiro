import 'package:flutter/services.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/platform.dart';

const _filesChannel = MethodChannel('com.qingnovel.masiro/files');

/// 只做（或几乎只做）墨水屏设备的厂商。
const _einkVendors = <String>[
  'onyx',
  'boox',
  'boyue',
  'likebook',
  'meebook',
  'bigme',
  'supernote',
  'ratta',
  'moaan',
  'dasung',
  'ireader',
  'zhangyue',
  'mobiscribe',
  'tolino',
];

/// 海信也做普通手机，只认墨水屏系列（A5 / A7 / A9 / Touch / Hi Reader）。
final _hisenseEink = RegExp(
  r'\b(a5|a7|a9)(\s?(pro|cc))*\b|hi ?reader|hisense touch|hlte20[23]',
);

/// Android 没有「是不是墨水屏」的系统接口，按厂商和型号判断。
bool isEinkDevice({
  required String manufacturer,
  required String brand,
  required String model,
}) {
  final vendor = '$manufacturer $brand'.toLowerCase();
  if (_einkVendors.any(vendor.contains)) {
    return true;
  }
  return vendor.contains('hisense') &&
      _hisenseEink.hasMatch(model.toLowerCase());
}

/// 墨水屏设备首次运行时自动打开无动画模式。
///
/// 只在从未设置过时生效：用户之后手动关闭，不会再被打开。
Future<void> enableReduceMotionOnEink(PreferencesRepository prefs) async {
  if (!isAndroid || prefs.hasReduceMotionPreference) {
    return;
  }
  try {
    final info = await _filesChannel.invokeMapMethod<String, String>(
      'deviceIdentity',
    );
    if (info == null) {
      return;
    }
    if (isEinkDevice(
      manufacturer: info['manufacturer'] ?? '',
      brand: info['brand'] ?? '',
      model: info['model'] ?? '',
    )) {
      await prefs.setReduceMotion(true);
    }
  } catch (error) {
    // 识别不出来就保持默认，用户仍可手动打开。
    getIt<Logger>().w('detect e-ink device failed: $error');
  }
}

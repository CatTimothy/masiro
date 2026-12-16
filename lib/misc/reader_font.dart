import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/platform.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 阅读字体（系统字体名，或导入的自定义字体）。
final ValueNotifier<String?> readerFontFamilyNotifier =
    ValueNotifier<String?>(null);

/// 自定义字体的 family 名（FontLoader 注册用）。
const String readerCustomFontFamily = 'reader_custom_font';

/// 软件界面字体（主题里选择；系统 / 阅读自定义字体 / 导入的界面字体）。
final ValueNotifier<String?> uiFontFamilyNotifier = ValueNotifier<String?>(null);

const String appCustomFontFamily = 'app_custom_font';

String? get activeUiFontFamily {
  final family = uiFontFamilyNotifier.value;
  if (family == 'reader') {
    return readerCustomFontFamily;
  }
  if (family == 'custom') {
    return appCustomFontFamily;
  }
  return null;
}

/// 非手机设备的阅读字号倍率。
///
/// 统一数据：手机上的字号值保持原样；大屏、平板和电脑使用同一套归一化
/// 数值，渲染时乘这个倍率。平板新版 21 号 → 26 / 21 × 21 = 旧版 26 号，
/// 手机 21 号仍是 21 号，这样手机备份到平板不需要再改字号。
const double readerNonPhoneFontScale = 26 / 21;

/// 纯计算部分，方便单测；桌面设备固定算作非手机。
double readerFontScaleFor({
  required bool desktop,
  required double shortestSide,
}) {
  if (desktop || shortestSide >= 600) {
    return readerNonPhoneFontScale;
  }
  return 1.0;
}

/// 当前设备的阅读字号倍率。平板/大屏按整块屏幕的最短边判断，横竖屏和平板
/// 分屏不会来回跳；手机横屏也仍然按手机处理，手机字号不变。
double readerFontScale(BuildContext context) {
  return readerFontScaleFor(
    desktop: isDesktop,
    shortestSide: _deviceShortestSide(context),
  );
}

/// 用整块 Display 判断设备形态，而不是当前窗口：平板上分屏后窗口最短边会
/// 变成手机尺寸，如果跟着窗口变，字号会突然缩小。鸿蒙的 Display size 可能
/// 是 0，读不到时回落到当前窗口。
double _deviceShortestSide(BuildContext context) {
  try {
    final display = View.of(context).display;
    if (display.size.width > 0 &&
        display.size.height > 0 &&
        display.devicePixelRatio > 0) {
      return (display.size / display.devicePixelRatio).shortestSide;
    }
  } catch (_) {
    // 走 MediaQuery 兜底
  }
  return MediaQuery.sizeOf(context).shortestSide;
}

/// 设置里存的是归一化字号；排版/绘制时转换成实际字号。
double effectiveReaderFontSize(BuildContext context, int storedSize) {
  return storedSize * readerFontScale(context);
}

/// 当前应使用的字体 family；null 表示系统默认。
String? get activeReaderFontFamily {
  final family = readerFontFamilyNotifier.value;
  if (family == null || family == 'system' || family.isEmpty) {
    return null;
  }
  if (family == 'custom') {
    return readerCustomFontFamily;
  }
  return null;
}

/// 把导入的字体注册到引擎（每次启动/导入后调用）。
Future<void> loadCustomReaderFont(PreferencesRepository prefs) async {
  final path = prefs.readerFontFilePath;
  if (path == null || path.isEmpty) {
    return;
  }
  final file = File(path);
  if (!await file.exists()) {
    return;
  }
  try {
    final bytes = await file.readAsBytes();
    final loader = FontLoader(readerCustomFontFamily)
      ..addFont(
        Future.value(ByteData.sublistView(bytes)),
      );
    await loader.load();
  } catch (_) {
    // 字体损坏就退回系统字体
  }
}

/// 把用户选择的字体文件复制进应用目录并返回新路径。
Future<String?> importReaderFontFile(List<int> bytes, String fileName) async {
  final dir = await getApplicationSupportDirectory();
  final fontDir = Directory(p.join(dir.path, 'reader_fonts'));
  if (!await fontDir.exists()) {
    await fontDir.create(recursive: true);
  }
  final ext = p.extension(fileName).toLowerCase();
  final target = File(p.join(fontDir.path, 'current$ext'));
  await target.writeAsBytes(bytes, flush: true);
  return target.path;
}

/// 注册界面自定义字体。
Future<void> loadCustomUiFont(PreferencesRepository prefs) async {
  final path = prefs.uiFontFilePath;
  if (path == null || path.isEmpty) {
    return;
  }
  final file = File(path);
  if (!await file.exists()) {
    return;
  }
  try {
    final bytes = await file.readAsBytes();
    final loader = FontLoader(appCustomFontFamily)
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  } catch (_) {
    // 字体损坏时回退默认
  }
}

/// 导入界面字体文件（与阅读字体分开放）。
Future<String?> importUiFontFile(List<int> bytes, String fileName) async {
  final dir = await getApplicationSupportDirectory();
  final fontDir = Directory(p.join(dir.path, 'app_fonts'));
  if (!await fontDir.exists()) {
    await fontDir.create(recursive: true);
  }
  final ext = p.extension(fileName).toLowerCase();
  final target = File(p.join(fontDir.path, 'current$ext'));
  await target.writeAsBytes(bytes, flush: true);
  return target.path;
}

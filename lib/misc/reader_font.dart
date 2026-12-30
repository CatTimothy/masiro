import 'dart:io';
import 'dart:ui' show FlutterView;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/app_configuration_repository.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/di/get_it.dart';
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

/// 阅读字号滑块的统一数值范围。老平板字号归一化后可能落到 10/11，
/// 所以下限从 12 放宽到 10；手机上已有字号不变。
const int readerMinFontSize = 10;
const int readerMaxFontSize = 32;

/// 行高滑块范围（字号的倍数）。
const double readerMinLineHeight = 1;
const double readerMaxLineHeight = 2.5;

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
  return readerDeviceShortestSide(View.of(context));
}

/// 给定 FlutterView 的设备最短边（逻辑像素）；Display 不可用时用视图尺寸。
double readerDeviceShortestSide(FlutterView view) {
  try {
    final display = view.display;
    if (display.size.width > 0 &&
        display.size.height > 0 &&
        display.devicePixelRatio > 0) {
      return (display.size / display.devicePixelRatio).shortestSide;
    }
  } catch (_) {
    // 走视图尺寸兜底
  }
  return (view.physicalSize / view.devicePixelRatio).shortestSide;
}

/// 非手机设备旧字号归一化：旧 26 → 新 21，保持显示大小基本不变。
int normalizedReaderFontSize(int storedSize) {
  final value = (storedSize / readerNonPhoneFontScale).round();
  return value.clamp(readerMinFontSize, readerMaxFontSize).toInt();
}

/// 首次启动时把非手机设备上已存的字号归一化。
///
/// 只改写非手机设备的当前设置，手机完全不动；用本地标记保证只做一次。
/// 标记会在备份里一起带走，因此“手机备份 → 平板”时手机上的 21 不会被
/// 当成旧平板字号再除一次。旧平板备份本身没有归一化信息，无法自动判断。
Future<void> migrateReaderFontSizeIfNeeded() async {
  final prefs = PreferencesRepository();
  if (prefs.readerFontScaleMigrated) {
    return;
  }
  if (!isDesktop) {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) {
      return;
    }
    final shortest = readerDeviceShortestSide(views.first);
    if (shortest <= 0) {
      // 读不到设备尺寸时不猜，免得把平板误标成手机、永远不再归一化。
      return;
    }
    if (shortest < 600) {
      await prefs.setReaderFontScaleMigrated(true);
      return;
    }
  }
  final repository = getIt<AppConfigurationRepository>();
  final config = await repository.getAppConfiguration();
  final normalized = normalizedReaderFontSize(config.fontSize);
  if (normalized != config.fontSize) {
    await repository.putAppConfiguration(
      config.copyWith(fontSize: normalized),
    );
  }
  await prefs.setReaderFontScaleMigrated(true);
}

/// 设置里存的是归一化字号；排版/绘制时转换成实际字号。
double effectiveReaderFontSize(BuildContext context, int storedSize) {
  return storedSize * readerFontScale(context);
}

/// 阅读正文样式：上下滚动与左右翻页共用，保证两种模式排版一致。
///
/// 系统字体缩放直接算进字号：分页量高用的 TextPainter 不会自动缩放，
/// 渲染时再放大就会比量出来的高，文字超出页面。
/// 因此正文要放在 [MediaQuery.withNoTextScaling] 里渲染。
TextStyle readerTextStyle(
  BuildContext context, {
  required int fontSize,
  double lineHeight = readerDefaultLineHeight,
}) {
  return DefaultTextStyle.of(context).style.copyWith(
        fontSize: MediaQuery.textScalerOf(context)
            .scale(effectiveReaderFontSize(context, fontSize)),
        height: lineHeight,
        fontFamily: activeReaderFontFamily,
      );
}

/// 选择阅读字体（`system` / `custom`）并立即生效。
Future<void> selectReaderFont(String family) async {
  readerFontFamilyNotifier.value = family;
  await PreferencesRepository().setReaderFontFamily(family);
}

/// 选字体文件并切换过去；取消或失败时返回 false。
Future<bool> importReaderFont() async {
  try {
    final picked = await pickFontFile();
    if (picked == null) {
      return false;
    }
    final path = await importReaderFontFile(picked.bytes, picked.name);
    if (path == null) {
      return false;
    }
    final prefs = PreferencesRepository();
    await prefs.setReaderFontFilePath(path);
    await loadCustomReaderFont(prefs);
    await selectReaderFont('custom');
    return true;
  } catch (error) {
    getIt<Logger>().w('import reader font failed: $error');
    return false;
  }
}

/// 删除导入的阅读字体并回到系统字体。
Future<void> removeReaderFont() async {
  final prefs = PreferencesRepository();
  final path = prefs.readerFontFilePath;
  if (path != null) {
    try {
      await File(path).delete();
    } catch (error) {
      // 文件已不在也继续清掉设置。
      getIt<Logger>().w('delete reader font failed: $error');
    }
  }
  await prefs.setReaderFontFilePath(null);
  await selectReaderFont('system');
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
const _fontFilesChannel = MethodChannel('com.qingnovel.masiro/files');

/// 选字体文件。鸿蒙没有 file_selector 插件，走 EntryAbility 的 pickFile
/// （DocumentViewPicker，拷到缓存后返回路径）；其它平台走 file_selector。
Future<({Uint8List bytes, String name})?> pickFontFile() async {
  if (isOhos) {
    try {
      final path = await _fontFilesChannel.invokeMethod<String>('pickFile');
      if (path == null || path.isEmpty) {
        return null;
      }
      final file = File(path);
      final data = await file.readAsBytes();
      try {
        await file.delete();
      } catch (_) {
        // 临时文件删除失败不影响导入。
      }
      if (data.isEmpty) {
        return null;
      }
      final list = Uint8List.fromList(data);
      final isOtf = list.length >= 4 &&
          list[0] == 0x4F &&
          list[1] == 0x54 &&
          list[2] == 0x54 &&
          list[3] == 0x4F;
      return (bytes: list, name: isOtf ? 'font.otf' : 'font.ttf');
    } catch (_) {
      return null;
    }
  }
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(label: '字体', extensions: ['ttf', 'otf']),
    ],
  );
  if (file == null) {
    return null;
  }
  return (bytes: Uint8List.fromList(await file.readAsBytes()), name: file.name);
}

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

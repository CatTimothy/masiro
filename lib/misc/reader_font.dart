import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 阅读字体（系统字体名，或导入的自定义字体）。
final ValueNotifier<String?> readerFontFamilyNotifier =
    ValueNotifier<String?>(null);

/// 自定义字体的 family 名（FontLoader 注册用）。
const String readerCustomFontFamily = 'reader_custom_font';

/// 当前应使用的字体 family；null 表示系统默认。
String? get activeReaderFontFamily {
  final family = readerFontFamilyNotifier.value;
  if (family == null || family == 'system' || family.isEmpty) {
    return null;
  }
  if (family == 'custom') {
    return readerCustomFontFamily;
  }
  return family;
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

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:image/image.dart' as img;
import 'package:logger/logger.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 下载封面/头像并生成带圆角的 PNG 快捷方式图标。
///
/// 失败时返回 null，由原生端回退到应用图标。
Future<String?> prepareShortcutIcon(String? rawUrl) async {
  final value = (rawUrl ?? '').trim();
  if (value.isEmpty) {
    return null;
  }
  final url = absoluteMasiroUrl(value);
  try {
    final dir = await getTemporaryDirectory();
    final name = 'masiro_shortcut_${sha1.convert(utf8.encode(url)).toString()}.png';
    final target = File(p.join(dir.path, name));
    if (await target.exists() && await target.length() > 0) {
      return target.path;
    }
    final source = await DefaultCacheManager().getSingleFile(url)
        .timeout(const Duration(seconds: 4));
    final bytes = await source.readAsBytes();
    final png = await Isolate.run(() => _roundedIconPng(bytes));
    if (png == null) {
      return null;
    }
    await target.writeAsBytes(png, flush: true);
    return target.path;
  } catch (error) {
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().w('shortcut icon failed: $url -> $error');
    }
    return null;
  }
}

Uint8List? _roundedIconPng(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    return null;
  }
  var rgba = decoded.convert(numChannels: 4);
  if (rgba.hasAlpha) {
    final background = img.Image(
      width: rgba.width,
      height: rgba.height,
      numChannels: 4,
    );
    background.clear(img.ColorRgb8(255, 255, 255));
    rgba = img.compositeImage(background, rgba);
  }
  // HarmonyOS 桌面快捷方式图标上限 100KB。
  for (final size in const [192, 160, 128, 96]) {
    final rounded = img.copyResizeCropSquare(
      rgba,
      size: size,
      radius: size * 0.24,
      antialias: true,
      interpolation: img.Interpolation.average,
    );
    final png = Uint8List.fromList(img.encodePng(rounded));
    if (png.length <= 100 * 1024) {
      return png;
    }
  }
  return null;
}

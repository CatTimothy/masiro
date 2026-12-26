import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:image/image.dart' as img;
import 'package:logger/logger.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/image_cache.dart';
import 'package:masiro/misc/platform.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

const _shortcutIconVersion = 3;

/// 下载封面/头像并生成带圆角的 PNG 快捷方式图标。
///
/// 失败时返回 null；内容快捷方式此时应中止，不要用应用图标静默兜底。
Future<String?> prepareShortcutIcon(String? rawUrl) async {
  final value = (rawUrl ?? '').trim();
  if (value.isEmpty) {
    return null;
  }
  final url = absoluteMasiroUrl(value);
  try {
    final dir = await getTemporaryDirectory();
    final digest = sha1.convert(utf8.encode(url)).toString();
    final name = 'masiro_shortcut_v${_shortcutIconVersion}_$digest.png';
    final target = File(p.join(dir.path, name));
    if (await target.exists() && await target.length() > 0) {
      return target.path;
    }
    final cache = isOhos ? ohosImageCache : DefaultCacheManager();
    final source = await cache.getSingleFile(url)
        .timeout(const Duration(seconds: 10));
    final bytes = await source.readAsBytes();
    final png = await Isolate.run(() => roundedShortcutIconPng(bytes));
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

Uint8List? roundedShortcutIconPng(Uint8List bytes) {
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
    background.clear(img.ColorRgba8(255, 255, 255, 255));
    rgba = img.compositeImage(background, rgba);
  }
  // image 4.2.0 对非正方形图片直接带 radius 缩放会抛 RangeError。
  // 先裁成正方形，再走圆角缩放，避开这个 bug。
  if (rgba.width != rgba.height) {
    final side = math.min(rgba.width, rgba.height);
    rgba = img.copyCrop(
      rgba,
      x: (rgba.width - side) ~/ 2,
      y: (rgba.height - side) ~/ 2,
      width: side,
      height: side,
    );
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

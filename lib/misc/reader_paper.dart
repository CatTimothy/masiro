import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/color_compat.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 让用户选一张背景图，并拷贝到应用目录（返回副本路径）。
/// 读取图片整体亮度（0 全黑 ~ 1 全白）。
/// 图片平均色 + 平均亮度（用极小的缩略图算，几十毫秒）。
Future<({double luminance, Color color})> paperImageStats(String path) async {
  try {
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 32);
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    frame.image.dispose();
    codec.dispose();
    if (data == null) {
      return (luminance: 0.5, color: const Color(0xFF17171B));
    }
    final pixels = data.buffer.asUint8List();
    var sum = 0.0;
    var r = 0.0;
    var g = 0.0;
    var b = 0.0;
    var count = 0;
    for (var i = 0; i + 3 < pixels.length; i += 4) {
      r += pixels[i];
      g += pixels[i + 1];
      b += pixels[i + 2];
      sum += 0.2126 * pixels[i] +
          0.7152 * pixels[i + 1] +
          0.0722 * pixels[i + 2];
      count++;
    }
    if (count == 0) {
      return (luminance: 0.5, color: const Color(0xFF17171B));
    }
    return (
      luminance: sum / count / 255,
      color: Color.fromARGB(
        255,
        (r / count).round(),
        (g / count).round(),
        (b / count).round(),
      ),
    );
  } catch (_) {
    return (luminance: 0.5, color: const Color(0xFF17171B));
  }
}

Future<double> paperImageLuminance(String path) async {
  try {
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 32);
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    frame.image.dispose();
    codec.dispose();
    if (data == null) {
      return 0.5;
    }
    final pixels = data.buffer.asUint8List();
    var sum = 0.0;
    var count = 0;
    for (var i = 0; i + 3 < pixels.length; i += 4) {
      final r = pixels[i] / 255;
      final g = pixels[i + 1] / 255;
      final b = pixels[i + 2] / 255;
      sum += 0.2126 * r + 0.7152 * g + 0.0722 * b;
      count++;
    }
    return count == 0 ? 0.5 : sum / count;
  } catch (_) {
    return 0.5;
  }
}

Future<String?> pickPaperImage() async {
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'image',
        extensions: ['jpg', 'jpeg', 'png', 'webp'],
      ),
    ],
  );
  if (file == null) {
    return null;
  }
  final documents = await getApplicationDocumentsDirectory();
  final dir = Directory('${documents.path}/reader_paper');
  if (!dir.existsSync()) {
    dir.createSync(recursive: true);
  }
  final extension = p.extension(file.path);
  final name = 'paper_${DateTime.now().millisecondsSinceEpoch}$extension';
  final copy = await File(file.path).copy(p.join(dir.path, name));
  return copy.path;
}

/// 阅读页纸张（背景）来源。
enum ReaderPaperMode {
  /// 跟随主题（默认，无自定义纸张）。
  theme,

  /// 纯色。
  color,

  /// 内置纸张（瓦片平铺）。
  builtin,

  /// 自定义图片。
  image;

  static ReaderPaperMode fromName(String? name) {
    return ReaderPaperMode.values.firstWhere(
      (mode) => mode.name == name,
      orElse: () => ReaderPaperMode.theme,
    );
  }
}

/// 自定义图片的填充方式。
enum ReaderPaperFit {
  /// 裁切铺满（等比缩放，溢出裁掉）。
  crop,

  /// 完整显示（留边）。
  contain,

  /// 拉伸铺满（会变形）。
  stretch;

  static ReaderPaperFit fromName(String? name) {
    return ReaderPaperFit.values.firstWhere(
      (fit) => fit.name == name,
      orElse: () => ReaderPaperFit.crop,
    );
  }
}

/// 内置纸张定义：瓦片 + 底色。
class BuiltinPaper {
  final String id;

  /// 整张纸张图（铺满一屏，等比裁切）。
  final String cover;

  /// 底色（图片加载失败或纯色兜底）。
  final Color baseColor;

  const BuiltinPaper({
    required this.id,
    required this.cover,
    required this.baseColor,
  });
}

const builtinPapers = <BuiltinPaper>[
  BuiltinPaper(
    id: 'vine_yellow',
    cover: 'assets/reader_themes/vine_yellow_full.jpg',
    baseColor: Color(0xFFF3DDB3),
  ),
];

BuiltinPaper? builtinPaperById(String? id) {
  for (final paper in builtinPapers) {
    if (paper.id == id) {
      return paper;
    }
  }
  return null;
}

/// 阅读页纸张设置（持久化在 SharedPreferences，会随备份一起导出）。
class ReaderPaper {
  final ReaderPaperMode mode;

  /// 纯色模式的背景色。
  final Color color;

  /// 内置纸张 id。
  final String builtin;

  /// 自定义图片路径（应用目录内的副本）。
  final String? imagePath;

  final ReaderPaperFit fit;

  /// 翻页时固定背景图案：true 保持整屏图案不动；false 新页图案随页覆盖旧页。
  final bool fixedTurnBackground;

  /// 深色纸张：在图片上叠一层暗色，文字自动转浅色。
  final bool dark;

  /// 文字颜色自动跟随纸张（深色纸张 → 浅色字）。
  final bool autoTextColor;

  /// 手动文字颜色（[autoTextColor] 为 false 时生效）。
  final Color textColor;

  /// 「完整显示」时的留白颜色。
  final Color letterboxColor;

  /// 自定义图片模糊度（0 表示不模糊）。
  final double blurSigma;

  /// 自定义图片黑白程度（0 原色，1 全黑白）。
  final double grayscale;

  /// 自定义图片整体是否偏暗（用来决定文字用浅色还是深色）。
  final bool imageIsDark;

  /// 自定义图片的平均色：图片还没解码出来时先铺这个颜色，避免闪出纸色。
  final Color imageColor;

  const ReaderPaper({
    this.mode = ReaderPaperMode.theme,
    this.color = const Color(0xFFF3DDB3),
    this.builtin = 'vine_yellow',
    this.imagePath,
    this.fit = ReaderPaperFit.crop,
    this.fixedTurnBackground = false,
    this.dark = false,
    this.autoTextColor = true,
    this.textColor = const Color(0xFF1F1F1F),
    this.letterboxColor = const Color(0xFFF3DDB3),
    this.blurSigma = 0,
    this.grayscale = 0,
    this.imageIsDark = false,
    this.imageColor = const Color(0xFF17171B),
  });

  bool get hasBackground => mode != ReaderPaperMode.theme;

  /// 顶栏/底栏底色：羊皮纸和自定义图片用黑色，纯色跟随纸张底色。
  Color barColor(BuildContext context) {
    if (!hasBackground) {
      return Theme.of(context).colorScheme.surface;
    }
    if (mode == ReaderPaperMode.color) {
      return surfaceColor(context);
    }
    return const Color(0xFF000000);
  }

  /// 顶栏/底栏文字与图标颜色。
  Color barForeground(BuildContext context) {
    if (!hasBackground) {
      return Theme.of(context).colorScheme.onSurface;
    }
    if (mode == ReaderPaperMode.color) {
      return effectiveTextColor(context);
    }
    return const Color(0xFFFFFFFF);
  }

  /// 不依赖 context 的纸张底色（路由层过渡用；夜间由调用方另行处理）。
  Color get staticSurfaceColor {
    switch (mode) {
      case ReaderPaperMode.theme:
        return const Color(0xFFF8F6FC);
      case ReaderPaperMode.color:
        return dark ? const Color(0xFF1E1E1E) : color;
      case ReaderPaperMode.builtin:
        final builtinPaper = builtinPaperById(builtin) ?? builtinPapers.first;
        return dark ? const Color(0xFF1E1E1E) : builtinPaper.baseColor;
      case ReaderPaperMode.image:
        return dark ? const Color(0xFF1E1E1E) : imageColor;
    }
  }

  /// 是否使用深色纸张：手动开了深色，或应用处于夜间模式。
  bool useDark(BuildContext context) =>
      dark || Theme.of(context).brightness == Brightness.dark;

  /// 翻页纸张背面的贴图：沿用当前纸张纹理（内置纸或自定义图片），
  /// 稍稍提亮，避免背面比正面更暗。主题/纯色模式没有额外纹理，返回 null。
  Future<ui.Image?> loadBackTexture({int targetWidth = 720}) async {
    try {
      Uint8List? bytes;
      switch (mode) {
        case ReaderPaperMode.theme:
        case ReaderPaperMode.color:
          return null;
        case ReaderPaperMode.builtin:
          final builtinPaper =
              builtinPaperById(builtin) ?? builtinPapers.first;
          final data = await rootBundle.load(builtinPaper.cover);
          bytes = data.buffer.asUint8List(
            data.offsetInBytes,
            data.lengthInBytes,
          );
        case ReaderPaperMode.image:
          final path = imagePath;
          if (path == null || path.isEmpty) {
            return null;
          }
          bytes = await File(path).readAsBytes();
      }
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: targetWidth,
      );
      final frame = await codec.getNextFrame();
      final source = frame.image;
      codec.dispose();
      final width = source.width;
      final height = source.height;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final paint = Paint();
      if (grayscale > 0) {
        final v = grayscale.clamp(0.0, 1.0).toDouble();
        final inv = 1 - v;
        paint.colorFilter = ColorFilter.matrix(<double>[
          0.2126 * v + inv, 0.7152 * v, 0.0722 * v, 0, 0,
          0.2126 * v, 0.7152 * v + inv, 0.0722 * v, 0, 0,
          0.2126 * v, 0.7152 * v, 0.0722 * v + inv, 0, 0,
          0, 0, 0, 1, 0,
        ]);
      }
      if (blurSigma > 0) {
        paint.imageFilter = ui.ImageFilter.blur(
          sigmaX: blurSigma,
          sigmaY: blurSigma,
        );
      }
      canvas.drawImage(source, Offset.zero, paint);
      // 纸背比正面亮一点；深色纸的背面单独压暗。
      canvas.drawRect(
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        Paint()
          ..color = dark
              ? const Color(0x99000000)
              : const Color(0x18FFFFFF),
      );
      final image = await recorder.endRecording().toImage(width, height);
      source.dispose();
      return image;
    } catch (_) {
      return null;
    }
  }

  /// 整屏底色（顶栏、底栏、状态栏区域跟随纸张）。
  Color surfaceColor(BuildContext context) {
    final isDark = useDark(context);
    switch (mode) {
      case ReaderPaperMode.theme:
        return Theme.of(context).scaffoldBackgroundColor;
      case ReaderPaperMode.color:
        return isDark ? const Color(0xFF1E1E1E) : color;
      case ReaderPaperMode.builtin:
        final builtinPaper = builtinPaperById(builtin) ?? builtinPapers.first;
        return isDark ? const Color(0xFF1E1E1E) : builtinPaper.baseColor;
      case ReaderPaperMode.image:
        return isDark ? const Color(0xFF1E1E1E) : imageColor;
    }
  }

  /// 正文/页眉使用的文字颜色。
  Color effectiveTextColor(BuildContext context) {
    if (!autoTextColor) {
      return textColor;
    }
    if (mode == ReaderPaperMode.theme) {
      return Theme.of(context).brightness == Brightness.dark
          ? Colors.white
          : const Color(0xFF1F1F1F);
    }
    const lightText = Color(0xFFE8E8E8);
    const darkText = Color(0xFF1F1F1F);
    final isDark = useDark(context);
    if (mode == ReaderPaperMode.color && !isDark) {
      // 深色纯色（黑/深灰）也要反色，按亮度判断，而不是只看深色开关
      return color.computeLuminance() < 0.45 ? lightText : darkText;
    }
    if (mode == ReaderPaperMode.image && !isDark) {
      // 自定义图片：按图片整体亮度决定文字颜色
      return imageIsDark ? Colors.white : darkText;
    }
    return isDark ? lightText : darkText;
  }

  ReaderPaper copyWith({
    ReaderPaperMode? mode,
    Color? color,
    String? builtin,
    String? imagePath,
    ReaderPaperFit? fit,
    bool? fixedTurnBackground,
    bool? dark,
    bool? autoTextColor,
    Color? textColor,
    Color? letterboxColor,
    double? blurSigma,
    double? grayscale,
    bool? imageIsDark,
    Color? imageColor,
  }) {
    return ReaderPaper(
      mode: mode ?? this.mode,
      color: color ?? this.color,
      builtin: builtin ?? this.builtin,
      imagePath: imagePath ?? this.imagePath,
      fit: fit ?? this.fit,
      fixedTurnBackground: fixedTurnBackground ?? this.fixedTurnBackground,
      dark: dark ?? this.dark,
      autoTextColor: autoTextColor ?? this.autoTextColor,
      textColor: textColor ?? this.textColor,
      letterboxColor: letterboxColor ?? this.letterboxColor,
      blurSigma: blurSigma ?? this.blurSigma,
      grayscale: grayscale ?? this.grayscale,
      imageIsDark: imageIsDark ?? this.imageIsDark,
      imageColor: imageColor ?? this.imageColor,
    );
  }

  /// 从本地设置读取。
  static ReaderPaper load([PreferencesRepository? repository]) {
    final prefs = repository ?? PreferencesRepository();
    return ReaderPaper(
      mode: ReaderPaperMode.fromName(prefs.readerPaperMode),
      color: Color(prefs.readerPaperColor),
      builtin: prefs.readerPaperBuiltin,
      imagePath: prefs.readerPaperImage,
      fit: ReaderPaperFit.fromName(prefs.readerPaperFit),
      fixedTurnBackground: prefs.readerPaperFixedTurnBackground,
      dark: prefs.readerPaperDark,
      autoTextColor: prefs.readerTextAutoColor,
      textColor: Color(prefs.readerTextColor),
      letterboxColor: Color(prefs.readerPaperLetterbox),
      blurSigma: prefs.readerPaperBlur,
      grayscale: prefs.readerPaperGrayscale,
      imageIsDark: prefs.readerPaperImageDark,
      imageColor: Color(prefs.readerPaperImageColor),
    );
  }

  /// 写回本地设置。
  Future<void> save([PreferencesRepository? repository]) async {
    final prefs = repository ?? PreferencesRepository();
    await prefs.setReaderPaperMode(mode.name);
    await prefs.setReaderPaperColor(colorToArgb32(color));
    await prefs.setReaderPaperBuiltin(builtin);
    await prefs.setReaderPaperImage(imagePath);
    await prefs.setReaderPaperFit(fit.name);
    await prefs.setReaderPaperFixedTurnBackground(fixedTurnBackground);
    await prefs.setReaderPaperDark(dark);
    await prefs.setReaderPaperLetterbox(colorToArgb32(letterboxColor));
    await prefs.setReaderPaperBlur(blurSigma);
    await prefs.setReaderPaperGrayscale(grayscale);
    await prefs.setReaderPaperImageDark(imageIsDark);
    await prefs.setReaderPaperImageColor(colorToArgb32(imageColor));
    await prefs.setTextAutoColor(autoTextColor);
    await prefs.setTextColor(colorToArgb32(textColor));
  }
}


/// 已经打过日志的图片 key（每张只记一次，避免刷屏）。
final Set<String> _loggedPaperImages = <String>{};

void _logPaperImageOnce(String key, String message) {
  if (_loggedPaperImages.contains(key)) {
    return;
  }
  _loggedPaperImages.add(key);
  if (getIt.isRegistered<Logger>()) {
    getIt<Logger>().i('reader-paper: $key $message');
  }
}

/// 背景图解码宽度：屏幕逻辑宽度 × 像素比（避免整张大图反复缩放导致卡顿）。
int _decodeWidth(BuildContext context) {
  final media = MediaQuery.maybeOf(context);
  if (media == null) {
    return 1080;
  }
  final width = (media.size.width * media.devicePixelRatio).round();
  return width.clamp(480, 2400);
}

/// 纸张设置的修订号：任何一项纸张设置变化都自增，阅读页据此立刻重绘。
final ValueNotifier<int> readerPaperRevision = ValueNotifier<int>(0);

/// 纸张背景层。
class ReaderBackground extends StatelessWidget {
  final ReaderPaper paper;

  /// true 时用 Positioned.fill 铺满父级 Stack。
  final bool fill;

  const ReaderBackground({
    super.key,
    required this.paper,
    this.fill = true,
  });

  @override
  Widget build(BuildContext context) {
    // 纸张设置一改（模糊/灰度/图片等）就重绘，不依赖上层重建
    return ValueListenableBuilder<int>(
      valueListenable: readerPaperRevision,
      builder: (context, _, __) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    // 直接读最新设置：上层传下来的 paper 可能是旧的
    final paper = ReaderPaper.load();
    if (paper.mode == ReaderPaperMode.theme) {
      return const SizedBox.shrink();
    }

    Widget child;
    switch (paper.mode) {
      case ReaderPaperMode.theme:
        child = const SizedBox.shrink();
      case ReaderPaperMode.color:
        child = ColoredBox(color: paper.color);
      case ReaderPaperMode.builtin:
        final builtin = builtinPaperById(paper.builtin) ?? builtinPapers.first;
        child = Image.asset(
          builtin.cover,
          fit: BoxFit.cover,
          // 限制解码分辨率：按屏幕宽度缓存，避免每次布局都重新缩放整张大图
          cacheWidth: _decodeWidth(context),
          gaplessPlayback: true,
          frameBuilder: (context, child, frame, wasSync) {
            _logPaperImageOnce(
              'asset:${builtin.cover}',
              'firstFrame=${frame != null} sync=$wasSync',
            );
            return child;
          },
          errorBuilder: (context, error, stackTrace) {
            _logPaperImageOnce(
              'asset:${builtin.cover}',
              'ERROR $error',
            );
            return ColoredBox(color: builtin.baseColor);
          },
        );
      case ReaderPaperMode.image:
        final path = paper.imagePath;
        if (path == null || path.isEmpty) {
          child = const SizedBox.shrink();
        } else {
          Widget image = Image.file(
            File(path),
            fit: switch (paper.fit) {
              ReaderPaperFit.crop => BoxFit.cover,
              ReaderPaperFit.contain => BoxFit.contain,
              ReaderPaperFit.stretch => BoxFit.fill,
            },
            cacheWidth: _decodeWidth(context),
            gaplessPlayback: true,
            frameBuilder: (context, child, frame, wasSync) {
              _logPaperImageOnce(
                'file:$path',
                'firstFrame=${frame != null} sync=$wasSync',
              );
              return child;
            },
            errorBuilder: (context, error, stackTrace) {
              _logPaperImageOnce('file:$path', 'ERROR $error');
              return const SizedBox.shrink();
            },
          );
          if (paper.grayscale > 0) {
            final v = paper.grayscale.clamp(0.0, 1.0);
            final inv = 1 - v;
            image = ColorFiltered(
              colorFilter: ColorFilter.matrix(<double>[
                (0.2126 * v + inv), 0.7152 * v, 0.0722 * v, 0, 0,
                0.2126 * v, (0.7152 * v + inv), 0.0722 * v, 0, 0,
                0.2126 * v, 0.7152 * v, (0.0722 * v + inv), 0, 0,
                0, 0, 0, 1, 0,
              ]),
              child: image,
            );
          }
          if (paper.blurSigma > 0) {
            image = ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: paper.blurSigma,
                sigmaY: paper.blurSigma,
              ),
              child: image,
            );
          }
          if (paper.fit == ReaderPaperFit.contain) {
            image = ColoredBox(color: paper.letterboxColor, child: image);
          }
          child = image;
        }
    }

    if (paper.useDark(context)) {
      child = Stack(
        fit: StackFit.expand,
        children: [
          child,
          const ColoredBox(color: Color(0xC0000000)),
        ],
      );
    }

    child = RepaintBoundary(child: SizedBox.expand(child: child));
    return fill ? Positioned.fill(child: child) : child;
  }
}


/// 一条与阅读背景一致的「纸带」：
/// 纯色 → 纯色；内置纸张/自定义图片 → 同一张背景图（按条带尺寸铺满）。
/// 用于创建/更新时间栏和底部章节信息栏，避免出现白条或文字重叠。
class PaperBand extends StatelessWidget {
  final ReaderPaper paper;

  /// 这条纸带在屏幕上的纵向起点：用它把整屏背景平移过来，
  /// 保证纹理与下方正文区完全对齐（自定义图片尤其明显）。
  final double topOffset;

  const PaperBand({super.key, required this.paper, this.topOffset = 0});

  @override
  Widget build(BuildContext context) {
    if (!paper.hasBackground) {
      return ColoredBox(color: paper.surfaceColor(context));
    }
    final screenHeight = MediaQuery.sizeOf(context).height;
    // 按父宽度铺满、按整屏高度绘制，再竖直平移到条带所在位置：
    // 与正文背景同源同坐标，不会出现错位缝，也不会横向偏移。
    return ClipRect(
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: -topOffset,
            height: screenHeight,
            child: ReaderBackground(paper: paper, fill: false),
          ),
        ],
      ),
    );
  }
}

/// 已解码的纸张图案缓存：翻页时用它把「纸面」画到页面上。
final Map<String, ui.Image> _paperPatternCache = {};

/// 取内置纸张的已解码图案；非内置纸张返回 null。
Future<ui.Image?> loadPaperPattern(ReaderPaper paper) async {
  String key;
  Uint8List? bytes;
  if (paper.mode == ReaderPaperMode.builtin) {
    final builtin = builtinPaperById(paper.builtin) ?? builtinPapers.first;
    key = 'asset:${builtin.cover}';
    final cached = _paperPatternCache[key];
    if (cached != null) {
      return cached;
    }
    try {
      final data = await rootBundle.load(builtin.cover);
      bytes = data.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  } else if (paper.mode == ReaderPaperMode.image) {
    final path = paper.imagePath;
    if (path == null || path.isEmpty) {
      return null;
    }
    key = 'file:$path';
    final cached = _paperPatternCache[key];
    if (cached != null) {
      return cached;
    }
    try {
      bytes = await File(path).readAsBytes();
    } catch (_) {
      return null;
    }
  } else {
    return null;
  }
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    _paperPatternCache[key] = frame.image;
    return frame.image;
  } catch (_) {
    return null;
  }
}

/// 预解码当前纸张（图片/内置纸）：切换纸张后立刻调用，
/// 避免进阅读页时首帧还没解码、时间栏位置先闪一下。
Future<void> precachePaperImage(
  BuildContext context,
  ReaderPaper paper,
) async {
  if (paper.mode != ReaderPaperMode.builtin &&
      paper.mode != ReaderPaperMode.image) {
    return;
  }
  final media = MediaQuery.of(context);
  final width =
      (media.size.width * media.devicePixelRatio).round().clamp(480, 2400);
  final ImageProvider<Object>? provider;
  switch (paper.mode) {
    case ReaderPaperMode.builtin:
      final builtin = builtinPaperById(paper.builtin) ?? builtinPapers.first;
      provider = ResizeImage(AssetImage(builtin.cover), width: width);
    case ReaderPaperMode.image:
      final path = paper.imagePath;
      provider = path == null || path.isEmpty
          ? null
          : ResizeImage(FileImage(File(path)), width: width);
    case ReaderPaperMode.theme:
    case ReaderPaperMode.color:
      provider = null;
  }
  if (provider == null) {
    return;
  }
  try {
    await precacheImage(provider, context);
  } catch (_) {
    // 解码失败不影响使用
  }
}

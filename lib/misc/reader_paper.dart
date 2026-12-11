import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/color_compat.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 让用户选一张背景图，并拷贝到应用目录（返回副本路径）。
/// 读取图片整体亮度（0 全黑 ~ 1 全白）。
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

  const ReaderPaper({
    this.mode = ReaderPaperMode.theme,
    this.color = const Color(0xFFF3DDB3),
    this.builtin = 'vine_yellow',
    this.imagePath,
    this.fit = ReaderPaperFit.crop,
    this.dark = false,
    this.autoTextColor = true,
    this.textColor = const Color(0xFF1F1F1F),
    this.letterboxColor = const Color(0xFFF3DDB3),
    this.blurSigma = 0,
    this.grayscale = 0,
    this.imageIsDark = false,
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
        return dark ? const Color(0xFF1E1E1E) : const Color(0xFFF3DDB3);
    }
  }

  /// 是否使用深色纸张：手动开了深色，或应用处于夜间模式。
  bool useDark(BuildContext context) =>
      dark || Theme.of(context).brightness == Brightness.dark;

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
        return isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF3DDB3);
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
    bool? dark,
    bool? autoTextColor,
    Color? textColor,
    Color? letterboxColor,
    double? blurSigma,
    double? grayscale,
    bool? imageIsDark,
  }) {
    return ReaderPaper(
      mode: mode ?? this.mode,
      color: color ?? this.color,
      builtin: builtin ?? this.builtin,
      imagePath: imagePath ?? this.imagePath,
      fit: fit ?? this.fit,
      dark: dark ?? this.dark,
      autoTextColor: autoTextColor ?? this.autoTextColor,
      textColor: textColor ?? this.textColor,
      letterboxColor: letterboxColor ?? this.letterboxColor,
      blurSigma: blurSigma ?? this.blurSigma,
      grayscale: grayscale ?? this.grayscale,
      imageIsDark: imageIsDark ?? this.imageIsDark,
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
      dark: prefs.readerPaperDark,
      autoTextColor: prefs.readerTextAutoColor,
      textColor: Color(prefs.readerTextColor),
      letterboxColor: Color(prefs.readerPaperLetterbox),
      blurSigma: prefs.readerPaperBlur,
      grayscale: prefs.readerPaperGrayscale,
      imageIsDark: prefs.readerPaperImageDark,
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
    await prefs.setReaderPaperDark(dark);
    await prefs.setReaderPaperLetterbox(colorToArgb32(letterboxColor));
    await prefs.setReaderPaperBlur(blurSigma);
    await prefs.setReaderPaperGrayscale(grayscale);
    await prefs.setReaderPaperImageDark(imageIsDark);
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

/// 纸张背景层。
class ReaderBackground extends StatelessWidget {
  final ReaderPaper paper;
  final bool fill;

  const ReaderBackground({
    super.key,
    required this.paper,
    this.fill = true,
  });

  @override
  Widget build(BuildContext context) {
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
      case ReaderPaperMode.image:
        child = PaperCanvas(paper: paper);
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

/// 用同一张已解码图片按「整屏坐标系」绘制纸张背景。
///
/// 整屏背景与时间栏纸带都用它，坐标与采样完全一致（FilterQuality.none），
/// 从机制上不会出现错位或接缝。
class PaperCanvas extends StatefulWidget {
  final ReaderPaper paper;

  const PaperCanvas({super.key, required this.paper});

  @override
  State<PaperCanvas> createState() => _PaperCanvasState();
}

class _PaperCanvasState extends State<PaperCanvas> {
  ui.Image? _image;
  String? _loadedKey;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybeLoad();
  }

  @override
  void didUpdateWidget(covariant PaperCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    _maybeLoad();
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _maybeLoad() async {
    final paper = widget.paper;
    final String key;
    final Object provider;
    if (paper.mode == ReaderPaperMode.builtin) {
      final builtin = builtinPaperById(paper.builtin) ?? builtinPapers.first;
      key = 'asset:${builtin.cover}';
      provider = AssetImage(builtin.cover);
    } else if (paper.mode == ReaderPaperMode.image && paper.imagePath != null) {
      key = 'file:${paper.imagePath}';
      provider = FileImage(File(paper.imagePath!));
    } else {
      return;
    }
    if (_loadedKey == key) {
      return;
    }
    _loadedKey = key;
    try {
      final stream = provider.resolve(ImageConfiguration.empty);
      final completer = Completer<ui.Image>();
      late final ImageStreamListener listener;
      listener = ImageStreamListener(
        (info, _) {
          if (!completer.isCompleted) {
            completer.complete(info.image);
          }
          stream.removeListener(listener);
        },
        onError: (error, stack) {
          if (!completer.isCompleted) {
            completer.completeError(error);
          }
          stream.removeListener(listener);
        },
      );
      stream.addListener(listener);
      final image = await completer.future;
      if (!mounted) {
        return;
      }
      setState(() {
        _image?.dispose();
        _image = image;
      });
      _logPaperImageOnce(key, 'painted');
    } catch (error) {
      _logPaperImageOnce(key, 'ERROR $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final paper = widget.paper;
    return CustomPaint(
      size: screen,
      painter: _PaperPainter(
        image: _image,
        screen: screen,
        fit: paper.fit,
        grayscale: paper.grayscale,
        blurSigma: paper.blurSigma,
        letterbox: paper.letterboxColor,
        baseColor: paper.mode == ReaderPaperMode.builtin
            ? (builtinPaperById(paper.builtin) ?? builtinPapers.first).baseColor
            : paper.letterboxColor,
      ),
    );
  }
}

class _PaperPainter extends CustomPainter {
  final ui.Image? image;
  final Size screen;
  final ReaderPaperFit fit;
  final double grayscale;
  final double blurSigma;
  final Color letterbox;
  final Color baseColor;

  _PaperPainter({
    required this.image,
    required this.screen,
    required this.fit,
    required this.grayscale,
    required this.blurSigma,
    required this.letterbox,
    required this.baseColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final img = image;
    final paint = Paint()..filterQuality = FilterQuality.none;
    if (img == null) {
      canvas.drawRect(Offset.zero & screen, Paint()..color = baseColor);
      return;
    }
    if (fit == ReaderPaperFit.contain) {
      canvas.drawRect(Offset.zero & screen, Paint()..color = letterbox);
    }
    final iw = img.width.toDouble();
    final ih = img.height.toDouble();
    Rect src;
    Rect dst;
    switch (fit) {
      case ReaderPaperFit.stretch:
        src = Rect.fromLTWH(0, 0, iw, ih);
        dst = Offset.zero & screen;
      case ReaderPaperFit.contain:
        final scale = math.min(screen.width / iw, screen.height / ih);
        final w = iw * scale;
        final h = ih * scale;
        src = Rect.fromLTWH(0, 0, iw, ih);
        dst = Rect.fromLTWH((screen.width - w) / 2, (screen.height - h) / 2, w, h);
      case ReaderPaperFit.crop:
        final scale = math.max(screen.width / iw, screen.height / ih);
        final w = screen.width / scale;
        final h = screen.height / scale;
        src = Rect.fromLTWH((iw - w) / 2, (ih - h) / 2, w, h);
        dst = Offset.zero & screen;
    }
    if (grayscale > 0) {
      final v = grayscale.clamp(0.0, 1.0);
      final inv = 1 - v;
      paint.colorFilter = ColorFilter.matrix(<double>[
        (0.2126 * v + inv), 0.7152 * v, 0.0722 * v, 0, 0,
        0.2126 * v, (0.7152 * v + inv), 0.0722 * v, 0, 0,
        0.2126 * v, 0.7152 * v, (0.0722 * v + inv), 0, 0,
        0, 0, 0, 1, 0,
      ]);
    }
    if (blurSigma > 0) {
      paint.imageFilter = ui.ImageFilter.blur(
        sigmaX: blurSigma,
        sigmaY: blurSigma,
      );
    }
    canvas.drawImageRect(img, src, dst, paint);
  }

  @override
  bool shouldRepaint(covariant _PaperPainter old) =>
      old.image != image ||
      old.screen != screen ||
      old.fit != fit ||
      old.grayscale != grayscale ||
      old.blurSigma != blurSigma ||
      old.letterbox != letterbox;
}

/// 一条与阅读背景一致的「纸带」：
/// 纯色 → 纯色；内置纸张/自定义图片 → 同一张背景图（按条带尺寸铺满）。
/// 用于创建/更新时间栏和底部章节信息栏，避免出现白条或文字重叠。
class PaperBand extends StatelessWidget {
  final ReaderPaper paper;

  /// 这条纸带在屏幕上的纵向起点。
  final double topOffset;

  const PaperBand({super.key, required this.paper, this.topOffset = 0});

  @override
  Widget build(BuildContext context) {
    if (!paper.hasBackground) {
      return ColoredBox(color: paper.surfaceColor(context));
    }
    final screen = MediaQuery.sizeOf(context);
    return ClipRect(
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: -topOffset,
            height: screen.height,
            child: PaperCanvas(paper: paper),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/color_compat.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 让用户选一张背景图，并拷贝到应用目录（返回副本路径）。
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
  final List<String> tiles;
  final Color baseColor;

  const BuiltinPaper({
    required this.id,
    required this.tiles,
    required this.baseColor,
  });
}

const builtinPapers = <BuiltinPaper>[
  BuiltinPaper(
    id: 'vine_yellow',
    tiles: [
      'assets/reader_themes/vine_yellow1.jpg',
      'assets/reader_themes/vine_yellow2.jpg',
      'assets/reader_themes/vine_yellow3.jpg',
    ],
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

  const ReaderPaper({
    this.mode = ReaderPaperMode.theme,
    this.color = const Color(0xFFF3DDB3),
    this.builtin = 'vine_yellow',
    this.imagePath,
    this.fit = ReaderPaperFit.crop,
    this.dark = false,
    this.autoTextColor = true,
    this.textColor = const Color(0xFF1F1F1F),
  });

  bool get hasBackground => mode != ReaderPaperMode.theme;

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
    return dark ? const Color(0xFFE8E8E8) : const Color(0xFF1F1F1F);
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
    await prefs.setTextAutoColor(autoTextColor);
    await prefs.setTextColor(colorToArgb32(textColor));
  }
}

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
        child = _TiledPaper(tiles: builtin.tiles, baseColor: builtin.baseColor);
      case ReaderPaperMode.image:
        final path = paper.imagePath;
        if (path == null || path.isEmpty) {
          child = const SizedBox.shrink();
        } else {
          child = Image.file(
            File(path),
            fit: switch (paper.fit) {
              ReaderPaperFit.crop => BoxFit.cover,
              ReaderPaperFit.contain => BoxFit.contain,
              ReaderPaperFit.stretch => BoxFit.fill,
            },
            errorBuilder: (context, error, stackTrace) =>
                const SizedBox.shrink(),
          );
        }
    }

    if (paper.dark) {
      child = Stack(
        fit: StackFit.expand,
        children: [
          child,
          const ColoredBox(color: Color(0xB8000000)),
        ],
      );
    }

    child = RepaintBoundary(child: SizedBox.expand(child: child));
    return fill ? Positioned.fill(child: child) : child;
  }
}

/// 瓦片平铺：三种瓦片轮流铺，减少重复感。
class _TiledPaper extends StatefulWidget {
  final List<String> tiles;
  final Color baseColor;

  const _TiledPaper({required this.tiles, required this.baseColor});

  @override
  State<_TiledPaper> createState() => _TiledPaperState();
}

class _TiledPaperState extends State<_TiledPaper> {
  final List<ui.Image> _images = [];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final images = <ui.Image>[];
    for (final tile in widget.tiles) {
      try {
        final data = await rootBundle.load(tile);
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        final frame = await codec.getNextFrame();
        images.add(frame.image);
        codec.dispose();
      } catch (_) {
        // 缺资源就少一种瓦片，不影响显示
      }
    }
    if (!mounted) {
      for (final image in images) {
        image.dispose();
      }
      return;
    }
    setState(() {
      _images
        ..clear()
        ..addAll(images);
    });
  }

  @override
  void dispose() {
    for (final image in _images) {
      image.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: widget.baseColor,
      child: CustomPaint(
        painter: _TilePainter(images: _images),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _TilePainter extends CustomPainter {
  final List<ui.Image> images;

  static const _tileSize = 200.0;

  const _TilePainter({required this.images});

  @override
  void paint(Canvas canvas, Size size) {
    if (images.isEmpty) {
      return;
    }
    final paint = Paint()..filterQuality = FilterQuality.low;
    final columns = (size.width / _tileSize).ceil();
    final rows = (size.height / _tileSize).ceil();
    for (var row = 0; row < rows; row++) {
      for (var column = 0; column < columns; column++) {
        final image = images[(row * columns + column) % images.length];
        final rect = Rect.fromLTWH(
          column * _tileSize,
          row * _tileSize,
          _tileSize,
          _tileSize,
        );
        canvas.drawImageRect(
          image,
          Rect.fromLTWH(
            0,
            0,
            image.width.toDouble(),
            image.height.toDouble(),
          ),
          rect,
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TilePainter oldDelegate) =>
      oldDelegate.images != images;
}

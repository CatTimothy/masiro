import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:masiro/misc/image_cache.dart';

/// Fixed-scale cover image that can reveal extra image above the original
/// content area. The source image is fitted to [contentHeight] (not the
/// extended viewport), and the content region keeps its original crop.
class NovelCoverBackground extends StatefulWidget {
  final String url;
  final double contentHeight;
  final double topExtension;

  const NovelCoverBackground({
    super.key,
    required this.url,
    required this.contentHeight,
    required this.topExtension,
  });

  @override
  State<NovelCoverBackground> createState() => _NovelCoverBackgroundState();
}

class _NovelCoverBackgroundState extends State<NovelCoverBackground> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ui.Image? _image;
  String? _resolvedUrl;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant NovelCoverBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _resolve();
    }
  }

  void _resolve() {
    final url = widget.url;
    if (url.isEmpty || _resolvedUrl == url) {
      return;
    }
    _resolvedUrl = url;
    _stream?.removeListener(_listener!);
    _stream = null;
    _listener = null;
    _image = null;
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      return;
    }
    final provider = CachedNetworkImageProvider(
      url,
      cacheManager: imageCacheManagerFor(ImageCacheKind.other),
    );
    final stream = provider.resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener(
      (info, _) {
        if (mounted) {
          setState(() => _image = info.image);
        }
      },
      onError: (Object error, StackTrace? stackTrace) {},
    );
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener!);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        return Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Color(0xFF1E1E1E)),
            if (_image != null)
              CustomPaint(
                painter: _FixedCoverPainter(
                  image: _image!,
                  contentHeight: widget.contentHeight,
                  topExtension: widget.topExtension,
                ),
                size: size,
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.45),
                    Colors.black.withValues(alpha: 0.55),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _FixedCoverPainter extends CustomPainter {
  final ui.Image image;
  final double contentHeight;
  final double topExtension;

  const _FixedCoverPainter({
    required this.image,
    required this.contentHeight,
    required this.topExtension,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || contentHeight <= 0) {
      return;
    }
    final iw = image.width.toDouble();
    final ih = image.height.toDouble();
    if (iw <= 0 || ih <= 0) {
      return;
    }
    // Match the old content-area cover calculation. The extra top extension
    // is only another window into the same scaled image; it does not affect
    // the scale or the content-area center.
    final scale = math.max(size.width / iw, contentHeight / ih);
    final drawW = iw * scale;
    final drawH = ih * scale;
    final left = (size.width - drawW) / 2;
    final contentTop = topExtension;
    final top = contentTop + (contentHeight - drawH) / 2;

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, iw, ih),
      Rect.fromLTWH(left, top, drawW, drawH),
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FixedCoverPainter oldDelegate) {
    return oldDelegate.image != image ||
        oldDelegate.contentHeight != contentHeight ||
        oldDelegate.topExtension != topExtension;
  }
}

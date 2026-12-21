import 'dart:typed_data';

import 'package:crop_your_image/crop_your_image.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:masiro/misc/context.dart';

class CroppedAvatarImage {
  final Uint8List bytes;
  final int width;
  final int height;

  const CroppedAvatarImage({
    required this.bytes,
    required this.width,
    required this.height,
  });
}

String _isChinese(BuildContext context) =>
    Localizations.localeOf(context).languageCode.startsWith('zh');

String _localized(
  BuildContext context, {
  required String zh,
  required String en,
}) =>
    _isChinese(context) ? zh : en;

/// 原生头像裁剪：支持拖动/缩放和按站点相同的角度旋转，确认后输出 WebP。
class AvatarCropScreen extends StatefulWidget {
  const AvatarCropScreen({super.key, required this.imageBytes});

  final Uint8List imageBytes;

  @override
  State<AvatarCropScreen> createState() => _AvatarCropScreenState();
}

class _AvatarCropScreenState extends State<AvatarCropScreen> {
  final _cropController = CropController();

  img.Image? _sourceImage;
  Uint8List? _displayBytes;
  Key _cropKey = UniqueKey();
  int _rotation = 0;
  bool _cropping = false;
  bool _prepared = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_prepared) {
      _prepared = true;
      _prepare();
    }
  }

  void _prepare() {
    try {
      var image = img.decodeImage(widget.imageBytes);
      if (image == null) {
        throw StateError('unsupported image');
      }
      image = img.bakeOrientation(image);
      final maxSide = image.width > image.height ? image.width : image.height;
      if (maxSide > 1000) {
        final scale = 1000 / maxSide;
        image = img.copyResize(
          image,
          width: (image.width * scale).round(),
          height: (image.height * scale).round(),
          interpolation: img.Interpolation.linear,
        );
      }
      _sourceImage = image;
      _displayBytes = img.encodePng(image);
    } catch (_) {
      _error = _localized(
        context,
        zh: '无法读取这张图片',
        en: 'Could not read this image.',
      );
    }
  }

  void _rotate(int degrees) {
    final source = _sourceImage;
    if (source == null || _cropping) {
      return;
    }
    final next = ((_rotation + degrees) % 360 + 360) % 360;
    final rotated = next == 0 ? source : img.copyRotate(source, angle: next);
    setState(() {
      _rotation = next;
      _displayBytes = img.encodePng(rotated);
      _cropKey = UniqueKey();
      _error = null;
    });
  }

  void _crop() {
    if (_cropping || _displayBytes == null) {
      return;
    }
    setState(() {
      _cropping = true;
      _error = null;
    });
    _cropController.crop();
  }

  void _onCropped(CropResult result) {
    switch (result) {
      case CropSuccess(:final croppedImage):
        try {
          final decoded = img.decodeImage(croppedImage);
          if (decoded == null) {
            throw StateError('crop result is not an image');
          }
          final webp = img.encodeWebP(
            decoded,
            lossless: false,
            quality: 92,
            method: 4,
          );
          if (!mounted) {
            return;
          }
          Navigator.of(context).pop(
            CroppedAvatarImage(
              bytes: webp,
              width: decoded.width,
              height: decoded.height,
            ),
          );
        } catch (_) {
          if (!mounted) {
            return;
          }
          setState(() {
            _cropping = false;
            _error = _localized(
              context,
              zh: '裁剪失败，请重试',
              en: 'Cropping failed. Please try again.',
            );
          });
        }
      case CropFailure():
        if (!mounted) {
          return;
        }
        setState(() {
          _cropping = false;
          _error = _localized(
            context,
            zh: '裁剪失败，请重试',
            en: 'Cropping failed. Please try again.',
          );
        });
    }
  }

  Widget _rotateButton(String label, int degrees) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: OutlinedButton(
        onPressed: _cropping ? null : () => _rotate(degrees),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(52, 38),
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
        child: Text(label, style: const TextStyle(fontSize: 12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = _localized(context, zh: '裁剪头像', en: 'Crop avatar');
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          TextButton(
            onPressed: _cropping || _displayBytes == null ? null : _crop,
            child: Text(_localized(context, zh: '确定', en: 'Done')),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: _error != null && _displayBytes == null
                        ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(_error!),
                              const SizedBox(height: 16),
                              TextButton(
                                onPressed: () => Navigator.of(context).pop(),
                                child: Text(
                                  _localized(context, zh: '返回', en: 'Back'),
                                ),
                              ),
                            ],
                          )
                        : _displayBytes == null
                            ? const CircularProgressIndicator()
                            : Stack(
                                alignment: Alignment.center,
                                children: [
                                  Crop(
                                    key: _cropKey,
                                    image: _displayBytes!,
                                    controller: _cropController,
                                    onCropped: _onCropped,
                                    aspectRatio: 1,
                                    withCircleUi: true,
                                    interactive: true,
                                    fixCropRect: true,
                                    maskColor: Colors.black.withAlpha(140),
                                    baseColor: Colors.black,
                                    progressIndicator:
                                        const CircularProgressIndicator(),
                                  ),
                                  if (_cropping)
                                    const Positioned(
                                      bottom: 12,
                                      child: CircularProgressIndicator(),
                                    ),
                                ],
                              ),
                  ),
                ),
              ),
            ),
            if (_error != null && _displayBytes != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  _rotateButton('-90°', -90),
                  _rotateButton('-45°', -45),
                  _rotateButton('-30°', -30),
                  _rotateButton('-15°', -15),
                  _rotateButton('+15°', 15),
                  _rotateButton('+30°', 30),
                  _rotateButton('+45°', 45),
                  _rotateButton('+90°', 90),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
              child: Text(
                _localized(
                  context,
                  zh: '拖动图片调整位置，双指或滚轮缩放，圆内为头像范围',
                  en:
                      'Drag to position, pinch or scroll to zoom. The circle is the avatar area.',
                ),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

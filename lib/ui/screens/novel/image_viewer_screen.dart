import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/desktop_save.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/toast.dart';

const _imageChannel = MethodChannel('com.qingnovel.masiro/files');

/// 全屏查看封面：黑底、左上返回、右上保存图片。
class ImageViewerScreen extends StatelessWidget {
  const ImageViewerScreen({super.key, required this.url, this.title});

  final String url;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final localPath = _localPath(url);
    final Widget image = localPath == null
        ? Image.network(
            url,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : const Center(
                    child: CircularProgressIndicator(
                      color: Colors.white,
                    ),
                  ),
            errorBuilder: (context, error, stack) => const Center(
              child: Icon(Icons.broken_image, color: Colors.white54),
            ),
          )
        : Image.file(
            File(localPath),
            fit: BoxFit.contain,
            errorBuilder: (context, error, stack) => const Center(
              child: Icon(Icons.broken_image, color: Colors.white54),
            ),
          );
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                maxScale: 4,
                child: Center(child: image),
              ),
            ),
            Positioned(
              left: 4,
              top: 4,
              child: IconButton(
                onPressed: () => context.pop(),
                icon: const Icon(Icons.arrow_back, color: Colors.white),
              ),
            ),
            Positioned(
              right: 4,
              top: 4,
              child: IconButton(
                onPressed: () => _save(context),
                icon: const Icon(Icons.download_rounded, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 离线章节的图片是本地文件；远程图片仍走网络。
  String? _localPath(String url) {
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return null;
    }
    if (url.startsWith('file://')) {
      try {
        return Uri.parse(url).toFilePath();
      } catch (_) {
        return null;
      }
    }
    return url.isEmpty ? null : url;
  }

  String _saveExtension(String value) {
    final path = Uri.tryParse(value)?.path ?? value;
    final dot = path.lastIndexOf('.');
    if (dot != -1 && dot > path.lastIndexOf('/')) {
      final extension = path.substring(dot + 1).toLowerCase();
      if (extension.isNotEmpty && extension.length <= 5) {
        return extension;
      }
    }
    return 'jpg';
  }

  String _mimeType(String extension) {
    return switch (extension) {
      'png' => 'image/png',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      'bmp' => 'image/bmp',
      _ => 'image/jpeg',
    };
  }

  Future<void> _save(BuildContext context) async {
    final localizations = context.localizations();
    try {
      final localPath = _localPath(url);
      final List<int> data;
      if (localPath != null) {
        data = await File(localPath).readAsBytes();
      } else {
        final response = await getIt<Dio>().get<List<int>>(
          url,
          options: Options(responseType: ResponseType.bytes),
        );
        data = response.data ?? const [];
      }
      final bytes = Uint8List.fromList(data);
      if (bytes.isEmpty) {
        localizations.operationFailed.toast();
        return;
      }
      final extension = _saveExtension(localPath ?? url);
      final mimeType = _mimeType(extension);
      final name =
          'masiro-${DateTime.now().millisecondsSinceEpoch}.$extension';
      if (isDesktop) {
        // 桌面端让用户选择保存位置。
        final path = await saveBytesWithPicker(
          suggestedName: name,
          bytes: bytes,
          mimeType: mimeType,
          extension: extension,
        );
        if (path == null) {
          return;
        }
      } else if (Platform.isAndroid || isOhos) {
        final savedPath = await _imageChannel.invokeMethod<String>(
          'saveWithPicker',
          {'name': name, 'bytes': bytes, 'mimeType': mimeType},
        );
        if (savedPath == null || !context.mounted) {
          return;
        }
      }
      if (!context.mounted) {
        return;
      }
      localizations.saved.toast();
    } catch (_) {
      if (context.mounted) {
        localizations.operationFailed.toast();
      }
    }
  }
}

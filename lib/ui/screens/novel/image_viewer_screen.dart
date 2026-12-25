import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/image_cache_usage.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/desktop_save.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

const _imageChannel = MethodChannel('com.qingnovel.masiro/files');

final _imageViewerCache = DefaultCacheManager();

/// 全屏查看封面：黑底、左上返回、右上保存图片。
class ImageViewerScreen extends StatelessWidget {
  const ImageViewerScreen({super.key, required this.url, this.title});

  final String url;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final localPath = _localPath(url);
    if (localPath == null) {
      ImageCacheUsageTracker.touch(url);
    }
    final Widget image;
    if (localPath != null) {
      image = Image.file(
        File(localPath),
        fit: BoxFit.contain,
        errorBuilder: (context, error, stack) => const Center(
          child: Icon(Icons.broken_image, color: Colors.white54),
        ),
      );
    } else if (isOhos) {
      image = Image.network(
        url,
        fit: BoxFit.contain,
        loadingBuilder: (context, child, progress) => progress == null
            ? child
            : const Center(
                child: AppLoadingIndicator(
                  color: Colors.white,
                ),
              ),
        errorBuilder: (context, error, stack) => const Center(
          child: Icon(Icons.broken_image, color: Colors.white54),
        ),
      );
    } else {
      // 先让查看器把网络图落到磁盘缓存；分享时直接拿缓存文件，
      // 不再重新走网络（之前第一次分享会等十几秒）。
      image = CachedNetworkImage(
        imageUrl: url,
        cacheManager: _imageViewerCache,
        fit: BoxFit.contain,
        imageBuilder: (context, imageProvider) => Image(
          image: imageProvider,
          fit: BoxFit.contain,
        ),
        placeholder: (context, url) => const Center(
          child: AppLoadingIndicator(color: Colors.white),
        ),
        errorWidget: (context, url, error) => const Center(
          child: Icon(Icons.broken_image, color: Colors.white54),
        ),
      );
    }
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
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: '分享',
                    onPressed: () => _share(context),
                    icon: const Icon(
                      Icons.ios_share_rounded,
                      color: Colors.white,
                    ),
                  ),
                  IconButton(
                    onPressed: () => _save(context),
                    icon: const Icon(
                      Icons.download_rounded,
                      color: Colors.white,
                    ),
                  ),
                ],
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

  Future<Uint8List> _loadBytes() async {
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
    return Uint8List.fromList(data);
  }

  String _shareFileName(String extension) {
    return 'masiro-${DateTime.now().millisecondsSinceEpoch}.$extension';
  }

  Future<void> _share(BuildContext context) async {
    final localizations = context.localizations();
    try {
      final localPath = _localPath(url);
      final extension = _saveExtension(localPath ?? url);
      final mimeType = _mimeType(extension);
      if (isOhos) {
        final bytes = await _loadBytes();
        if (bytes.isEmpty) {
          localizations.operationFailed.toast();
          return;
        }
        final dir = await getTemporaryDirectory();
        final file = File(p.join(dir.path, _shareFileName(extension)));
        await file.writeAsBytes(bytes);
        final shared = await _imageChannel.invokeMethod<bool>(
          'shareFile',
          {'path': file.path},
        );
        if (shared ?? false) {
          return;
        }
      }
      File? file;
      if (localPath != null) {
        final local = File(localPath);
        if (await local.exists()) {
          file = local;
        }
      }
      if (file == null) {
        try {
          file = await _imageViewerCache.getSingleFile(url);
        } catch (_) {
          file = null;
        }
      }
      if (file == null || !await file.exists()) {
        final bytes = await _loadBytes();
        if (bytes.isEmpty) {
          localizations.operationFailed.toast();
          return;
        }
        final dir = await getTemporaryDirectory();
        file = File(p.join(dir.path, _shareFileName(extension)));
        await file.writeAsBytes(bytes);
      }
      if (!context.mounted) {
        return;
      }
      final size = MediaQuery.sizeOf(context);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: mimeType)],
          sharePositionOrigin: Rect.fromLTWH(0, 0, size.width, size.height),
        ),
      );
    } catch (_) {
      if (context.mounted) {
        localizations.operationFailed.toast();
      }
    }
  }

  Future<void> _save(BuildContext context) async {
    final localizations = context.localizations();
    try {
      final bytes = await _loadBytes();
      if (bytes.isEmpty) {
        localizations.operationFailed.toast();
        return;
      }
      final localPath = _localPath(url);
      final extension = _saveExtension(localPath ?? url);
      final mimeType = _mimeType(extension);
      final name = _shareFileName(extension);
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
      } else if (Platform.isIOS) {
        // 优先走 iOS 原生相册保存；没有权限或原生调用失败时，退回系统分享
        // 面板，至少还能让用户自己存到照片/「文件」。
        var savedToGallery = false;
        try {
          savedToGallery = await _imageChannel.invokeMethod<bool>(
                'saveImageToGallery',
                {'name': name, 'bytes': bytes},
              ) ??
              false;
        } catch (_) {
          savedToGallery = false;
        }
        if (savedToGallery) {
          localizations.saved.toast();
          return;
        }
        final dir = await getTemporaryDirectory();
        final file = File(p.join(dir.path, name));
        await file.writeAsBytes(bytes);
        if (!context.mounted) {
          return;
        }
        final size = MediaQuery.sizeOf(context);
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path, mimeType: mimeType)],
            // iPad 上分享面板是 popover，需要一个非零锚点；用整屏矩形兜底。
            sharePositionOrigin: Rect.fromLTWH(0, 0, size.width, size.height),
          ),
        );
        return;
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

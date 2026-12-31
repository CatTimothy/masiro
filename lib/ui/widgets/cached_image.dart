import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/image_cache_usage.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/image_cache.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

class CachedImage extends StatelessWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final bool showProgressIndicator;
  final bool showErrorPlaceholder;
  final VoidCallback? onLoaded;
  final VoidCallback? onFirstFrame;
  final VoidCallback? onError;
  final Duration fadeInDuration;
  final ImageCacheKind cacheKind;

  /// 解码宽度（物理像素）。列表里的小封面按显示尺寸解码，省内存和上传时间。
  final int? decodeWidth;

  const CachedImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit,
    this.showProgressIndicator = true,
    this.showErrorPlaceholder = true,
    this.onLoaded,
    this.onFirstFrame,
    this.onError,
    this.fadeInDuration = const Duration(milliseconds: 200),
    this.cacheKind = ImageCacheKind.other,
    this.decodeWidth,
  });

  bool get _isRemote => url.startsWith('http://') || url.startsWith('https://');

  @override
  Widget build(BuildContext context) {
    if (!_isRemote) {
      final path = url.startsWith('file://')
          ? Uri.parse(url).toFilePath()
          : url;
      return Image.file(
        File(path),
        width: width,
        height: height,
        fit: fit,
        // 离线章节里的图片是本地文件；坏图只显示占位，不要打印网络错误。
        errorBuilder: (context, error, stackTrace) => const Center(
          child: Icon(Icons.broken_image_outlined),
        ),
      );
    }
    return CachedNetworkImage(
      cacheManager: imageCacheManagerFor(cacheKind),
      width: width,
      height: height,
      imageUrl: url,
      fit: fit,
      fadeInDuration: fadeInDuration,
      memCacheWidth: decodeWidth,
      imageBuilder: (context, imageProvider) {
        ImageCacheUsageTracker.touch(url, kind: cacheKind);
        if (onLoaded != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            onLoaded?.call();
          });
        }
        return Image(
          // 传进来的是原图；用同样的尺寸才会命中上面已解码的那张。
          image: ResizeImage.resizeIfNeeded(decodeWidth, null, imageProvider),
          width: width,
          height: height,
          fit: fit,
          frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
            if (onFirstFrame != null &&
                (frame != null || wasSynchronouslyLoaded)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                onFirstFrame?.call();
              });
            }
            return child;
          },
        );
      },
      progressIndicatorBuilder: (context, url, progress) {
        if (!showProgressIndicator) {
          return const SizedBox(width: 1, height: 1);
        }
        // 不再铺一层灰底，只显示居中的进度圈。
        return Center(
          child: SizedBox(
            width: 36,
            height: 36,
            // 服务器没给总大小时进度为 null，会一直转圈。
            child: progress.progress == null
                ? const AppLoadingIndicator(strokeWidth: 2.5)
                : CircularProgressIndicator(
                    strokeWidth: 2.5,
                    value: progress.progress,
                  ),
          ),
        );
      },
      errorWidget: (context, url, error) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          onError?.call();
        });
        if (getIt.isRegistered<Logger>()) {
          getIt<Logger>().w('image failed: $url -> $error');
        }
        // 鸿蒙上缓存仓库偶尔不可用（网络抖动时也会失败）：
        // 退回直连加载，至少不会一直转圈。
        if (showErrorPlaceholder) {
          if (isOhos) {
            return Image.network(
              url,
              width: width,
              height: height,
              fit: fit,
              errorBuilder: (context, error, stackTrace) => const Center(
                child: Icon(Icons.broken_image_outlined),
              ),
            );
          }
          return const Center(
            child: Icon(Icons.broken_image_outlined),
          );
        }
        return const SizedBox(width: 1, height: 1);
      },
    );
  }
}

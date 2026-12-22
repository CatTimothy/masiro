import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:logger/logger.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/platform.dart';

/// 鸿蒙没有 sqflite，flutter_cache_manager 默认的数据库实现不可用；
/// 改用 JSON 文件记录缓存元数据，既能缓存图片，又不依赖原生数据库。
final CacheManager ohosImageCache = CacheManager(
  Config(
    'masiroOhosImages',
    stalePeriod: const Duration(days: 7),
    maxNrOfCacheObjects: 300,
    repo: JsonCacheInfoRepository(databaseName: 'masiro_images'),
  ),
);

class CachedImage extends StatelessWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final bool showProgressIndicator;
  final bool showErrorPlaceholder;
  final VoidCallback? onLoaded;
  final VoidCallback? onError;

  const CachedImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit,
    this.showProgressIndicator = true,
    this.showErrorPlaceholder = true,
    this.onLoaded,
    this.onError,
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
      cacheManager: isOhos ? ohosImageCache : null,
      width: width,
      height: height,
      imageUrl: url,
      fit: fit,
      imageBuilder: onLoaded == null
          ? null
          : (context, imageProvider) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                onLoaded?.call();
              });
              return Image(
                image: imageProvider,
                width: width,
                height: height,
                fit: fit,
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
            child: CircularProgressIndicator(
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

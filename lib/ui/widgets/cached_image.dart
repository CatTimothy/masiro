import 'package:cached_network_image/cached_network_image.dart';
import 'package:logger/logger.dart';
import 'package:masiro/di/get_it.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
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

  const CachedImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit,
  });

  @override
  Widget build(BuildContext context) {
    // 鸿蒙上 CachedNetworkImage 的缓存仓库走不通，表现为一直转圈；
    // 这里直接用 Image.network（无磁盘缓存，但能正常显示），失败时给占位图。
    if (isOhos) {
      return Image.network(
        url,
        width: width,
        height: height,
        fit: fit,
        loadingBuilder: (context, child, progress) {
          if (progress == null) {
            return child;
          }
          return Center(
            child: SizedBox(
              width: 36,
              height: 36,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                value: progress.expectedTotalBytes == null
                    ? null
                    : progress.cumulativeBytesLoaded /
                        progress.expectedTotalBytes!,
              ),
            ),
          );
        },
        errorBuilder: (context, error, stackTrace) {
          if (getIt.isRegistered<Logger>()) {
            getIt<Logger>().w('image failed: $url -> $error');
          }
          return const Center(child: Icon(Icons.broken_image_outlined));
        },
      );
    }
    return CachedNetworkImage(
      cacheManager: isOhos ? ohosImageCache : null,
      width: width,
      height: height,
      imageUrl: url,
      fit: fit,
      progressIndicatorBuilder: (context, url, progress) {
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
        return const Center(
          child: Icon(Icons.broken_image_outlined),
        );
      },
    );
  }
}

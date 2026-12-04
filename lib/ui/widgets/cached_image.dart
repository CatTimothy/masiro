import 'package:cached_network_image/cached_network_image.dart';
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
    required this.width,
    required this.height,
    this.fit,
  });

  @override
  Widget build(BuildContext context) {
    return CachedNetworkImage(
      cacheManager: isOhos ? ohosImageCache : null,
      width: width,
      height: height,
      imageUrl: url,
      fit: fit,
      progressIndicatorBuilder: (context, url, progress) {
        return Container(
          color: Colors.black45,
          child: Center(
            child: SizedBox(
              width: 40,
              height: 40,
              child: CircularProgressIndicator(
                value: progress.progress,
              ),
            ),
          ),
        );
      },
      errorWidget: (context, url, error) {
        return Container(
          color: Colors.black45,
          child: const Center(
            child: Icon(Icons.error),
          ),
        );
      },
    );
  }
}

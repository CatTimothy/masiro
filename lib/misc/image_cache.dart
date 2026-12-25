import 'package:flutter_cache_manager/flutter_cache_manager.dart';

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

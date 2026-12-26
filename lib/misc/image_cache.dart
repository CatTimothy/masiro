import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:masiro/misc/platform.dart';

/// 图片缓存类别。头像单独一套缓存，便于独立清理和统计。
enum ImageCacheKind {
  other,
  avatar,
}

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

/// 鸿蒙头像缓存，独立仓库、独立 key，不参与普通图片清理。
final CacheManager ohosAvatarImageCache = CacheManager(
  Config(
    'masiroOhosAvatars',
    stalePeriod: const Duration(days: 3650),
    maxNrOfCacheObjects: 1000,
    repo: JsonCacheInfoRepository(databaseName: 'masiro_avatars'),
  ),
);

CacheManager? _avatarImageCache;

CacheManager imageCacheManagerFor(ImageCacheKind kind) {
  if (kind == ImageCacheKind.avatar) {
    if (isOhos) {
      return ohosAvatarImageCache;
    }
    return _avatarImageCache ??= CacheManager(
      Config(
        'masiroAvatars',
        stalePeriod: const Duration(days: 3650),
        maxNrOfCacheObjects: 1000,
      ),
    );
  }
  return isOhos ? ohosImageCache : DefaultCacheManager();
}

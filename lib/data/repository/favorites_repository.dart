import 'package:injectable/injectable.dart';
import 'package:masiro/data/repository/favorites_page_cache.dart';
import 'package:masiro/data/repository/home_widget_service.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/account_session_notifier.dart';

@lazySingleton
class FavoritesRepository {
  FavoritesRepository() {
    accountSessionRevision.addListener(_onAccountSessionChanged);
  }

  final _masiroRepository = getIt<MasiroRepository>();
  final _cache = const FavoritesPageCacheStore();

  List<Novel>? _cachedFavorites;

  bool _needsRefresh = false;

  bool get needsRefresh => _needsRefresh;
  int _cacheRevision = 0;

  int? _ownerUserId;

  void _onAccountSessionChanged() {
    _ownerUserId = null;
    _cachedFavorites = null;
    _needsRefresh = true;
  }

  Future<int?> _currentUserId() async {
    try {
      return (await getIt<UserRepository>().getCurrentUser())?.userId;
    } catch (_) {
      return null;
    }
  }

  Future<void> _syncOwner() async {
    final userId = await _currentUserId();
    if (_ownerUserId != userId) {
      _ownerUserId = userId;
      _cachedFavorites = null;
      _needsRefresh = false;
    }
  }

  Future<List<Novel>?> loadCachedFavorites() async {
    await _syncOwner();
    final ownerUserId = _ownerUserId;
    if (ownerUserId == null) {
      return null;
    }
    if (_cachedFavorites != null) {
      return List.from(_cachedFavorites!);
    }
    final cached = await _cache.load(ownerUserId);
    if (cached != null) {
      _cachedFavorites = cached;
    }
    return cached == null ? null : List.from(cached);
  }

  Future<List<Novel>> getFavorites() async {
    await _syncOwner();
    if (_ownerUserId == null) {
      return const <Novel>[];
    }
    if (_needsRefresh) {
      return refreshFavorites();
    }
    final cached = await loadCachedFavorites();
    if (cached != null) {
      return cached;
    }
    return _fetchFavorites();
  }

  /// 静默校对收藏；只返回是否发生变化，失败时保留旧缓存。
  Future<bool> revalidateFavorites() async {
    await _syncOwner();
    final ownerUserId = _ownerUserId;
    if (ownerUserId == null) {
      return false;
    }
    final previous =
        _cachedFavorites ?? await _cache.load(ownerUserId) ?? const <Novel>[];
    final revision = _cacheRevision;
    final fetched = await _masiroRepository.getFavorites();
    if (await _currentUserId() != ownerUserId) {
      _ownerUserId = null;
      _cachedFavorites = null;
      _needsRefresh = true;
      return false;
    }
    // 校验期间用户取消了收藏：旧列表不能覆盖刚刚更新的缓存。
    if (revision != _cacheRevision) {
      return false;
    }
    final changed = !_sameNovelList(previous, fetched);
    _cachedFavorites = fetched;
    _needsRefresh = false;
    await _cache.save(ownerUserId, fetched);
    return changed;
  }

  /// 在线搜索用户的收藏（keyword 传给 collection 接口）。
  Future<List<Novel>> searchFavorites(String keyword) async {
    await _syncOwner();
    if (_ownerUserId == null) {
      return const <Novel>[];
    }
    if (keyword.trim().isEmpty) {
      return getFavorites();
    }
    final ownerUserId = _ownerUserId;
    final fetched = await _masiroRepository.getFavorites(
      keyword: keyword.trim(),
    );
    if (await _currentUserId() != ownerUserId) {
      _ownerUserId = null;
      _cachedFavorites = null;
      _needsRefresh = true;
      return searchFavorites(keyword);
    }
    return fetched;
  }

  Future<List<Novel>> refreshFavorites() async {
    await _syncOwner();
    if (_ownerUserId == null) {
      _cachedFavorites = null;
      _needsRefresh = false;
      return const <Novel>[];
    }
    return _fetchFavorites();
  }

  Future<List<Novel>> _fetchFavorites() async {
    final ownerUserId = _ownerUserId;
    if (ownerUserId == null) {
      return const <Novel>[];
    }
    final revision = _cacheRevision;
    final fetched = await _masiroRepository.getFavorites();
    final currentUserId = await _currentUserId();
    if (currentUserId != ownerUserId) {
      // 请求期间切换了账号：这次结果不能再显示，按新账号重新拉一次。
      _ownerUserId = currentUserId;
      _cachedFavorites = null;
      _needsRefresh = false;
      if (currentUserId == null) {
        return const <Novel>[];
      }
      return _fetchFavorites();
    }
    // 请求期间用户取消了收藏：不能用旧结果覆盖新缓存。
    if (revision != _cacheRevision) {
      final cached = _cachedFavorites;
      return cached == null ? const <Novel>[] : List.from(cached);
    }
    _cachedFavorites = fetched;
    _needsRefresh = false;
    await _cache.save(ownerUserId, fetched);
    return List.from(fetched);
  }

  Future<void> addToFavorites(int novelId, String csrfToken) async {
    await _masiroRepository.addNovelToFavorites(novelId, csrfToken);
    _needsRefresh = true;
    HomeWidgetService.instance.scheduleUpdate();
  }

  Future<void> removeFromFavorites(int novelId, String csrfToken) async {
    await _masiroRepository.removeNovelFromFavorites(novelId, csrfToken);
    _cacheRevision++;
    _cachedFavorites?.removeWhere((novel) => novel.id == novelId);
    final ownerUserId = _ownerUserId;
    if (ownerUserId != null && _cachedFavorites != null) {
      await _cache.save(ownerUserId, _cachedFavorites!);
    }
    _needsRefresh = true;
    HomeWidgetService.instance.scheduleUpdate();
  }

  Future<void> removeCachedFavorite(int novelId) async {
    _cacheRevision++;
    await _syncOwner();
    final ownerUserId = _ownerUserId;
    final cached =
        _cachedFavorites ??
        (ownerUserId == null ? null : await _cache.load(ownerUserId));
    if (cached == null) {
      _needsRefresh = true;
      return;
    }
    cached.removeWhere((novel) => novel.id == novelId);
    _cachedFavorites = cached;
    if (ownerUserId != null) {
      await _cache.save(ownerUserId, cached);
    }
    _needsRefresh = true;
  }

  void setNeedsRefresh(bool needsRefresh) {
    _needsRefresh = needsRefresh;
  }
}

bool _sameNovelList(List<Novel> previous, List<Novel> next) {
  if (previous.length != next.length) {
    return false;
  }
  for (var i = 0; i < previous.length; i++) {
    if (previous[i] != next[i]) {
      return false;
    }
  }
  return true;
}

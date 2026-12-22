import 'package:injectable/injectable.dart';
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

  List<Novel>? _cachedFavorites;

  bool _needsRefresh = false;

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

  Future<List<Novel>> getFavorites() async {
    await _syncOwner();
    if (_ownerUserId == null) {
      return const <Novel>[];
    }
    if (_needsRefresh) {
      return refreshFavorites();
    }
    if (_cachedFavorites != null) {
      return List.from(_cachedFavorites!);
    }
    return _fetchFavorites();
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
    _cachedFavorites = fetched;
    _needsRefresh = false;
    return List.from(fetched);
  }

  Future<void> addToFavorites(int novelId, String csrfToken) async {
    await _masiroRepository.addNovelToFavorites(novelId, csrfToken);
    _needsRefresh = true;
    HomeWidgetService.instance.scheduleUpdate();
  }

  Future<void> removeFromFavorites(int novelId, String csrfToken) async {
    await _masiroRepository.removeNovelFromFavorites(novelId, csrfToken);
    _cachedFavorites?.removeWhere((novel) => novel.id == novelId);
    _needsRefresh = true;
    HomeWidgetService.instance.scheduleUpdate();
  }

  void setNeedsRefresh(bool needsRefresh) {
    _needsRefresh = needsRefresh;
  }
}

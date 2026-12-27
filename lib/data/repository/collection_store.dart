import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:masiro/data/repository/favorites_repository.dart';
import 'package:masiro/data/repository/home_widget_service.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/account_session_notifier.dart';

/// 全应用共享的「我的收藏」状态。
///
/// 页面重建（比如重新搜索）时状态不丢；首次使用会从收藏列表拉一次真实数据。
class CollectionStore extends ChangeNotifier {
  CollectionStore._() {
    accountSessionRevision.addListener(_onAccountSessionChanged);
  }

  /// 全局单例：跨页面、跨搜索共享同一份收藏状态。
  static final instance = CollectionStore._();

  final _repository = getIt<MasiroRepository>();
  final _favoritesRepository = getIt<FavoritesRepository>();

  final Set<int> _ids = {};
  bool _loaded = false;
  Future<void>? _loading;
  int? _ownerUserId;

  /// 是否已经有可用的收藏状态（缓存或网络至少成功一次）。
  bool get isLoaded => _loaded;

  /// 是否正在后台加载/校正收藏状态。
  bool get isLoading => _loading != null;

  bool contains(int novelId) => _ids.contains(novelId);

  Future<int?> _currentUserId() async {
    try {
      return (await getIt<UserRepository>().getCurrentUser())?.userId;
    } catch (_) {
      return null;
    }
  }

  void _onAccountSessionChanged() {
    _ownerUserId = null;
    _loaded = false;
    _loading = null;
    _ids.clear();
    notifyListeners();
    if (hasListeners) {
      unawaited(ensureLoaded());
    }
  }

  Future<void> _syncOwner() async {
    final userId = await _currentUserId();
    if (_ownerUserId != userId) {
      _ownerUserId = userId;
      _loaded = false;
      _ids.clear();
    }
  }

  /// 先使用本地收藏缓存给搜索页一个准确状态，再在后台用网络校正。
  Future<void> ensureLoaded() {
    if (_loaded) {
      return Future<void>.value();
    }
    final pending = _loading;
    if (pending != null) {
      return pending;
    }
    final future = _load();
    _loading = future;
    return future.whenComplete(() {
      if (identical(_loading, future)) {
        _loading = null;
      }
    });
  }

  Future<void> _load() async {
    await _syncOwner();
    final ownerUserId = _ownerUserId;
    if (ownerUserId == null) {
      return;
    }

    // 1. 本地缓存先上屏。收藏列表可能很大，缓存能让搜索页图标立即正确。
    try {
      final cached = await _favoritesRepository.loadCachedFavorites();
      if (await _currentUserId() != ownerUserId) {
        return;
      }
      if (cached != null) {
        _ids
          ..clear()
          ..addAll(cached.map((novel) => novel.id));
        _loaded = true;
        notifyListeners();
      }
    } catch (_) {
      // 缓存不可用就继续尝试网络。
    }

    // 2. 后台校正完整收藏列表；失败时保留缓存，不能把已有收藏清空。
    try {
      await _favoritesRepository.revalidateFavorites();
      final novels = await _favoritesRepository.getFavorites();
      if (await _currentUserId() != ownerUserId) {
        return;
      }
      _ids
        ..clear()
        ..addAll(novels.map((novel) => novel.id));
      _loaded = true;
      notifyListeners();
    } catch (_) {
      // 没有缓存且网络失败时保持“未知”，搜索页不会误显示为未收藏。
    }
  }

  /// 明确取消收藏；返回是否成功。
  ///
  /// 与 toggle 不同，这个入口不依赖本地是否已加载收藏 ID，
  /// 用于收藏列表里已经确认在收藏中的作品。
  Future<bool> remove(int novelId) async {
    await _syncOwner();
    final ok = await _repository.setCollected(novelId, collected: false);
    if (!ok) {
      return false;
    }
    _ids.remove(novelId);
    try {
      await getIt<FavoritesRepository>().removeCachedFavorite(novelId);
    } catch (_) {
      // 收藏页缓存更新失败不能阻止当前页面立即移除；下次刷新会再校正。
    }
    HomeWidgetService.instance.scheduleUpdate();
    notifyListeners();
    return true;
  }

  /// 切换收藏；返回是否成功。
  Future<bool> toggle(int novelId) async {
    await _syncOwner();
    await ensureLoaded();
    final next = !_ids.contains(novelId);
    final ok = await _repository.setCollected(novelId, collected: next);
    if (!ok) {
      return false;
    }
    if (next) {
      _ids.add(novelId);
    } else {
      _ids.remove(novelId);
    }
    getIt<FavoritesRepository>().setNeedsRefresh(true);
    HomeWidgetService.instance.scheduleUpdate();
    notifyListeners();
    return true;
  }
}

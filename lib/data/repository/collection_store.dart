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

  final Set<int> _ids = {};
  bool _loaded = false;
  int? _ownerUserId;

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

  /// 首次调用会请求一次收藏列表，之后直接用缓存。
  Future<void> ensureLoaded() async {
    await _syncOwner();
    if (_loaded || _ownerUserId == null) {
      return;
    }
    _loaded = true;
    final ownerUserId = _ownerUserId;
    try {
      final novels = await _repository.getFavorites();
      if (await _currentUserId() != ownerUserId) {
        return;
      }
      _ids
        ..clear()
        ..addAll(novels.map((novel) => novel.id));
      notifyListeners();
    } catch (_) {
      if (_ownerUserId == ownerUserId) {
        _loaded = false;
      }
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

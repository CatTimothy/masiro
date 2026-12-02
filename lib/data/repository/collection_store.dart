import 'package:flutter/foundation.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/di/get_it.dart';

/// 全应用共享的「我的收藏」状态。
///
/// 页面重建（比如重新搜索）时状态不丢；首次使用会从收藏列表拉一次真实数据。
class CollectionStore extends ChangeNotifier {
  CollectionStore._();

  /// 全局单例：跨页面、跨搜索共享同一份收藏状态。
  static final instance = CollectionStore._();

  final _repository = getIt<MasiroRepository>();

  final Set<int> _ids = {};
  bool _loaded = false;

  bool contains(int novelId) => _ids.contains(novelId);

  /// 首次调用会请求一次收藏列表，之后直接用缓存。
  Future<void> ensureLoaded() async {
    if (_loaded) {
      return;
    }
    _loaded = true;
    try {
      final novels = await _repository.getFavorites();
      _ids
        ..clear()
        ..addAll(novels.map((novel) => novel.id));
      notifyListeners();
    } catch (_) {
      _loaded = false;
    }
  }

  /// 切换收藏；返回是否成功。
  Future<bool> toggle(int novelId) async {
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
    notifyListeners();
    return true;
  }
}

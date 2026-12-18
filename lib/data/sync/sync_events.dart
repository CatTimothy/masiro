import 'dart:async';

import 'package:masiro/data/sync/sync_types.dart';

/// 本地数据变化事件。同步服务订阅它来标记待同步；它自己不依赖同步服务，
/// 避免 PreferencesRepository / DAO 与 SyncService 形成循环依赖。
class SyncEvents {
  SyncEvents._();

  static final SyncEvents instance = SyncEvents._();

  final StreamController<SyncCategory> _controller =
      StreamController<SyncCategory>.broadcast(sync: true);

  Stream<SyncCategory> get changes => _controller.stream;

  /// 某个 SharedPreferences 键发生写入。设备本地键不会发出事件。
  void preferenceChanged(String key) {
    final category = syncCategoryForPreferenceKey(key);
    if (category != null) {
      _controller.add(category);
    }
  }

  /// 账号、阅读记录或设置实体发生写入。
  void categoryChanged(SyncCategory category) {
    _controller.add(category);
  }
}

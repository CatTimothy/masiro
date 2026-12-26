import 'package:flutter/foundation.dart';

/// 首页分页的稳定标识。保存标识而不是下标，避免以后在左侧新增分页时错位。
abstract final class HomeTabId {
  static const discover = 'discover';
  static const translated = 'translated';
  static const original = 'original';
  static const announcement = 'announcement';
  static const novelRecommendation = 'novelRecommendation';
  static const forumRecommendation = 'forumRecommendation';
  static const random = 'random';

  /// 旧版本保存的是下标；迁移到稳定标识。
  static String fromLegacyIndex(int index) => switch (index) {
        0 => translated,
        1 => original,
        2 => announcement,
        3 => novelRecommendation,
        4 => forumRecommendation,
        5 => random,
        _ => translated,
      };
}

/// 当前首页分页标识（进程内），供设置页在开启「启动时恢复上次分页」时取基线。
String currentHomeTabId = HomeTabId.translated;

/// 旧代码仍可能在设置页保存/读取的下标。
int currentHomeTabIndex = 1;


/// 首页双击刷新发现页时自增；发现页按当前横竖屏选择自己的刷新动画。
final ValueNotifier<int> homeDiscoverRefreshTrigger = ValueNotifier<int>(0);

void requestHomeDiscoverRefresh() {
  homeDiscoverRefreshTrigger.value++;
}

import 'package:flutter/foundation.dart';

/// 当前登录账号或账号数据发生切换时自增。
///
/// 页面、收藏缓存和桌面小组件依赖账号的快照都应据此丢弃旧账号数据。
final ValueNotifier<int> accountSessionRevision = ValueNotifier<int>(0);

void notifyAccountSessionChanged() {
  accountSessionRevision.value++;
}

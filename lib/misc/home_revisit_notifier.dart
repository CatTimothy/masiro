import 'package:flutter/foundation.dart';

/// 从其它 tab 回到首页时自增，首页据此按「刷新频率」决定是否刷新。
final ValueNotifier<int> homeRevisit = ValueNotifier<int>(0);

void notifyHomeRevisited() {
  homeRevisit.value++;
}

import 'package:flutter/foundation.dart';

/// 从其它 tab 回到首页时自增，首页据此按「刷新频率」决定是否刷新。
final ValueNotifier<int> homeRevisit = ValueNotifier<int>(0);

/// 账号切换后强制刷新首页；首页栏目与推荐是按账号返回的。
final ValueNotifier<int> homeAccountSwitched = ValueNotifier<int>(0);

void notifyHomeRevisited() {
  homeRevisit.value++;
}

void notifyHomeAccountSwitched() {
  homeAccountSwitched.value++;
}

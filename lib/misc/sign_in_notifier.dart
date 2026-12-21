import 'package:flutter/foundation.dart';

/// 自动签到完成后自增，更多页据此重新拉取账号资料刷新签到状态。
final ValueNotifier<int> signInVersion = ValueNotifier<int>(0);

/// 头像/账号资料发生变化后自增，更多页据此刷新资料卡。
final ValueNotifier<int> profileVersion = ValueNotifier<int>(0);

void notifySignInFinished() {
  signInVersion.value++;
}

void notifyProfileUpdated() {
  profileVersion.value++;
}

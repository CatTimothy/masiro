import 'package:flutter/foundation.dart';

/// 全局「登录已过期」信号：请求层发现 cookie 失效时置为 true，
/// 首页/阅读页监听后弹一次底部提示，用户重新登录后清除。
final ValueNotifier<bool> authExpired = ValueNotifier<bool>(false);

void markAuthExpired() {
  if (!authExpired.value) {
    authExpired.value = true;
  }
}

void clearAuthExpired() {
  if (authExpired.value) {
    authExpired.value = false;
  }
}

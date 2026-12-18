import 'package:flutter/foundation.dart';

/// 底栏双击时通知当前页面：回到顶部 / 刷新。
///
/// 页面在 initState 里注册，dispose 时移除；同一个 key 对应一个页面。
class ScrollResetNotifier {
  ScrollResetNotifier._();

  static final instance = ScrollResetNotifier._();

  final _listeners = <String, VoidCallback>{};

  void register(String key, VoidCallback callback) {
    _listeners[key] = callback;
  }

  void unregister(String key) {
    _listeners.remove(key);
  }

  /// 触发对应页面的处理（回顶部或刷新）。
  void trigger(String key) {
    _listeners[key]?.call();
  }
}

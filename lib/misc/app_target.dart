/// 系统卡片/通知点击后跳转的目标。原生侧也使用同样的字符串。
class AppTarget {
  const AppTarget._();

  static const String syncTasks = 'sync-tasks';
  static const String downloads = 'downloads';
  static const String noticePush = 'notice-push';
}

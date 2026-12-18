/// 把 `2026-12-02 08:23:19` 这样的时间转成「8分钟前」这样的相对时间。
String timeAgo(String raw, {DateTime? now}) {
  final parsed = DateTime.tryParse(raw.replaceFirst(' ', 'T'));
  if (parsed == null) {
    return raw;
  }
  final current = now ?? DateTime.now();
  final diff = current.difference(parsed);
  if (diff.isNegative) {
    return '刚刚';
  }
  if (diff.inMinutes < 1) {
    return '刚刚';
  }
  if (diff.inMinutes < 60) {
    return '${diff.inMinutes}分钟前';
  }
  if (diff.inHours < 24) {
    return '${diff.inHours}小时前';
  }
  if (diff.inDays == 1) {
    return '昨天';
  }
  if (diff.inDays < 30) {
    return '${diff.inDays}天前';
  }
  if (diff.inDays < 365) {
    return '${diff.inDays ~/ 30}个月前';
  }
  return '${diff.inDays ~/ 365}年前';
}

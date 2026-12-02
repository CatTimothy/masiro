/// 临时调试用：从「所有小说」页的 HTML/脚本里挖出筛选相关的接口与数据。
///
/// 站点筛选是 JS 渲染的，表单不在静态 HTML 里，因此这里重点抓：
/// 1. 所有 `/admin/...` 链接
/// 2. 脚本里的 ajax/fetch 目标地址
/// 3. 含 tag / sort / status 等关键字的脚本片段
/// 定位完成后本文件与入口一并删除。
/// 从 JS 源码里挑出与筛选参数相关的行。
List<String> summarizeScriptHits(String path, String js) {
  final hits = <String>[];
  for (final line in js.split('\n')) {
    final lower = line.toLowerCase();
    if (!lower.contains('tag') &&
        !lower.contains('sort') &&
        !lower.contains('status') &&
        !lower.contains('loadmorenovels') &&
        !lower.contains('filter') &&
        !lower.contains('novels?')) {
      continue;
    }
    final text = line.trim();
    if (text.isEmpty) {
      continue;
    }
    hits.add('$path :: ${text.length > 240 ? '${text.substring(0, 240)}…' : text}');
    if (hits.length >= 80) {
      break;
    }
  }
  return hits;
}

List<String> summarizeFilterForm(String html) {
  final lines = <String>[];
  final seen = <String>{};

  void add(String line) {
    final text = line.length > 300 ? '${line.substring(0, 300)}…' : line;
    if (lines.length >= 200 || !seen.add(text)) {
      return;
    }
    lines.add(text);
  }

  // 1) 指向 admin 的链接
  for (final m in RegExp(r'(?:href="|["\x27])((?:https?://masiro\.me)?/admin[^"\x27\s<>]*)')
      .allMatches(html)) {
    add('ADMIN_URL ${m.group(1)}');
  }

  // 2) 脚本里的 ajax / fetch 目标
  for (final m in RegExp(
    r'''(?:url\s*:\s*|\.(?:get|post|ajax)\(\s*|\bfetch\(\s*)["']([^"']+)["']''',
  ).allMatches(html)) {
    add('AJAX_URL ${m.group(1)}');
  }

  // 3) 含关键字的内联脚本片段
  for (final script in RegExp(r'<script[^>]*>([\s\S]*?)</script>')
      .allMatches(html)) {
    final body = script.group(1)!.trim();
    if (body.isEmpty) {
      continue;
    }
    final lower = body.toLowerCase();
    if (!lower.contains('tag') &&
        !lower.contains('sort') &&
        !lower.contains('status') &&
        !lower.contains('novels')) {
      continue;
    }
    add('SCRIPT ${body.replaceAll(RegExp(r'\s+'), ' ')}');
  }

  // 4) 页面引用的脚本地址，供上层继续抓取
  for (final m in RegExp(r'<script[^>]*src="([^"]+)"').allMatches(html)) {
    add('SCRIPT_SRC ${m.group(1)}');
  }

  return lines;
}

import 'dart:ui';

import 'package:masiro/misc/app_version.dart';

/// Version-specific updater notes displayed once after a new version is opened.
///
/// Keep this in sync with [appVersion] and pubspec.yaml when releasing.
const Map<String, Map<String, List<String>>> appChangelog = <String, Map<String, List<String>>>{
  '3.2.0': {
    'zh': [
      '消息中心和首页/论坛未读红点支持本地缓存，打开时先显示上次内容',
      '详情页新增封面背景显示，并支持延伸到状态栏和顶栏',
      '详情页新增返回顶部按钮',
      '章节目录新增全部展开/收起和倒序/正序图标按钮',
      '无动画模式新增电子书翻页闪烁选项',
      '设置分类折叠状态支持本地记忆',
      '修复评论区“查看更多回复”显示异常',
      '优化大屏横屏时详情页封面与简介的左右对齐',
      '修复关闭顶栏背景后白天模式状态栏图标仍为白色的问题',
      '新增版本更新内容弹窗，并在设置中支持重置提醒',
    ],
    'zh_Hant': [
      '訊息中心和首頁/論壇未讀紅點支援本機快取，開啟時先顯示上次內容',
      '詳情頁新增封面背景顯示，並支援延伸到狀態列和頂欄',
      '詳情頁新增返回頂部按鈕',
      '章節目錄新增全部展開/收起和倒序/正序圖示按鈕',
      '無動畫模式新增電子書翻頁閃爍選項',
      '設定分類摺疊狀態支援本機記憶',
      '修正留言區「查看更多回覆」顯示異常',
      '最佳化大螢幕橫向時詳情頁封面與簡介的左右對齊',
      '修正關閉頂欄背景後日間模式狀態列圖示仍為白色的問題',
      '新增版本更新內容彈窗，並在設定中支援重設提醒',
    ],
    'en': [
      'Message center and home/forum unread dots now cache locally and show cached content first',
      'Novel details now support a cover background that can extend behind the status and top bars',
      'Added a back-to-top button on novel details',
      'Chapter lists now have icon buttons for expand/collapse all and reverse/normal order',
      'Added an e-ink page flash option under Reduce motion',
      'Settings section collapse state is now remembered locally',
      'Fixed the comments “view more replies” button showing an incorrect count',
      'Improved alignment of the cover and brief on large landscape screens',
      'Fixed status bar icons staying white in light mode after disabling the top background',
      'Added a one-time update-notes dialog with a reset option in settings',
    ],
  },
};

const List<String> _fallbackZh = <String>['本次更新包含界面体验、性能与稳定性改进。'];
const List<String> _fallbackZhHant = <String>['本次更新包含介面體驗、效能與穩定性改進。'];
const List<String> _fallbackEn = <String>[
  'This update includes interface, performance, and stability improvements.',
];

List<String> changelogForVersion(String version, Locale locale) {
  final entry = appChangelog[version];
  final isHant = locale.languageCode == 'zh' && locale.scriptCode == 'Hant';
  final key = locale.languageCode == 'en'
      ? 'en'
      : isHant
          ? 'zh_Hant'
          : 'zh';
  final notes = entry?[key] ?? entry?['zh'];
  if (notes != null && notes.isNotEmpty) {
    return notes;
  }
  return switch (key) {
    'en' => _fallbackEn,
    'zh_Hant' => _fallbackZhHant,
    _ => _fallbackZh,
  };
}

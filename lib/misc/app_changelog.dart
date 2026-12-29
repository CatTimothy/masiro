import 'dart:ui';

import 'package:masiro/misc/app_version.dart';

/// Version-specific updater notes displayed once after a new version is opened.
///
/// Keep this in sync with [appVersion] and pubspec.yaml when releasing.
const Map<String, Map<String, List<String>>> appChangelog = <String, Map<String, List<String>>>{
  '3.2.1': {
    'zh': [
      '检查更新新增「GitHub 下载」和「软件内下载」两个入口',
      '软件内下载会按当前平台、Flutter 版本和 Android ABI 自动匹配 GitHub Release 安装包',
      '下载过程中显示进度，可取消',
      '下载完成后校验文件大小和 SHA-256，再调用系统安装流程',
      'Android 下载完成后直接调用系统安装器，不再进入通用文件选择流程',
      '未授予「安装未知应用」权限时会跳转设置页，授权返回后自动继续安装',
      'HarmonyOS / iOS 调用系统打开文件，由用户选择已安装的软件打开；Windows / macOS / Linux 打开对应的安装包',
      'Android 安装包按目标 ABI 过滤插件 native 库：arm64-v8a 包只保留 arm64-v8a',
      '通用包保留 arm64-v8a、armeabi-v7a、x86_64，不再包含没有 Flutter 引擎的 x86 目录',
      'Android 安装包继续不使用 --split-per-abi，各包内部版本号统一为 3210',
      '详情页背景在高度测量完成前使用深色占位，不再先铺错位背景',
      '背景图缓存命中时也会在图片首帧和页面转场就绪后淡入，不再直接出现',
    ],
    'zh_Hant': [
      '檢查更新新增「GitHub 下載」和「軟體內下載」兩個入口',
      '軟體內下載會依目前平台、Flutter 版本和 Android ABI 自動匹配 GitHub Release 安裝包',
      '下載過程顯示進度，可取消',
      '下載完成後驗證檔案大小和 SHA-256，再呼叫系統安裝流程',
      'Android 下載完成後直接呼叫系統安裝器，不再進入通用檔案選擇流程',
      '未授予「安裝未知應用」權限時會跳轉設定頁，授權返回後自動繼續安裝',
      'HarmonyOS / iOS 呼叫系統開啟檔案，由使用者選擇已安裝的軟體開啟；Windows / macOS / Linux 開啟對應安裝包',
      'Android 安裝包依目標 ABI 過濾插件 native 庫：arm64-v8a 包只保留 arm64-v8a',
      '通用包保留 arm64-v8a、armeabi-v7a、x86_64，不再包含沒有 Flutter 引擎的 x86 目錄',
      'Android 安裝包繼續不使用 --split-per-abi，各包內部版本號統一為 3210',
      '詳情頁背景在高度測量完成前使用深色佔位，不再先鋪錯位背景',
      '背景圖快取命中時也會在圖片首幀和頁面轉場就緒後淡入，不再直接出現',
    ],
    'en': [
      'Update checks now offer GitHub download and in-app download',
      'In-app download picks the GitHub Release package for the current platform, Flutter version, and Android ABI',
      'Downloads show progress and can be cancelled',
      'Downloaded files are verified by size and SHA-256 before entering the system install flow',
      'Android launches the system installer directly after download, without entering the generic file chooser',
      'If the install-unknown-apps permission is missing, the app opens settings and continues installing after the user returns',
      'HarmonyOS and iOS open the file through the system so the user can choose an installed app; Windows, macOS, and Linux open the corresponding installer',
      'Android packages filter plugin native libraries by target ABI: the arm64-v8a package contains only arm64-v8a',
      'The universal package contains arm64-v8a, armeabi-v7a, and x86_64, and no longer includes the engine-less x86 directory',
      'Android packages still avoid --split-per-abi and share the internal version code 3210',
      'The detail background now uses a dark placeholder until its height is measured, instead of painting at the wrong height first',
      'Cached background images now fade in after the first image frame and page transition instead of appearing immediately',
    ],
  },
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
      '阅读设置支持行高和分类收起；简介与评论字号放大 15%',
      '新增全局无动画模式：关闭页面转场、翻页和工具栏动画，并把阅读方向改为左右翻页',
      '收藏支持按阅读记录 / 更新时间 / 书名 / 站点顺序排序，支持全部 / 读过 / 没读过筛选，并增加总数和历史入口',
      '搜索支持空关键词、显示已选筛选条件、点击标签搜索，并可在当前页修改条件',
      '自动下载读过的章节（默认关闭）；下载管理默认显示已下载，章节选择列表标出已下载章节',
      '正文图片支持点击切换主面板、长按全屏；修复最后一章翻页卡死和图片手势设置不生效',
      '站内链接统一进入原生页面，分享统一使用 masi.ro 短链；内置网页支持分享，外部网站使用系统浏览器',
      'Android 设置新增用本应用打开真白萌链接',
      'WebDAV 同步范围开关修改后立即保存，同步任务页增加设置入口',
      '论坛卡片长按可收藏 / 取消收藏；首页小说推荐改用作品卡片',
      '收藏页顶部标签支持连续滑动切换，指示条使用弹性动画',
      'Windows 安装器支持简体 / 繁体中文并改用软件图标；修复 Linux 托盘恢复窗口黑屏和托盘菜单显示',
      '修复收藏超过一页时丢失第一页、长按菜单不立即显示和搜索筛选状态异常等问题',
      '修复搜索结果和收藏卡片书签状态同步不及时的问题',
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
      '閱讀設定支援行高和分類收起；簡介與留言字號放大 15%',
      '新增全域無動畫模式：關閉頁面轉場、翻頁與工具列動畫，並把閱讀方向改為左右翻頁',
      '收藏支援按閱讀記錄 / 更新時間 / 書名 / 站點順序排序，支援全部 / 讀過 / 沒讀過篩選，並增加總數和歷史入口',
      '搜尋支援空關鍵字、顯示已選篩選條件、點擊標籤搜尋，並可在目前頁面修改條件',
      '自動下載讀過的章節（預設關閉）；下載管理預設顯示已下載，章節選擇清單標出已下載章節',
      '正文圖片支援點擊切換主面板、長按全螢幕；修正最後一章翻頁卡死和圖片手勢設定不生效',
      '站內連結統一進入原生頁面，分享統一使用 masi.ro 短連結；內建網頁支援分享，外部網站使用系統瀏覽器',
      'Android 設定新增用本應用開啟真白萌連結',
      'WebDAV 同步範圍開關修改後立即儲存，同步任務頁增加設定入口',
      '論壇卡片長按可收藏 / 取消收藏；首頁小說推薦改用作品卡片',
      '收藏頁頂部標籤支援連續滑動切換，指示條使用彈性動畫',
      'Windows 安裝器支援簡體 / 繁體中文並改用軟體圖示；修正 Linux 托盤恢復視窗黑屏和托盤選單顯示',
      '修正收藏超過一頁時遺失第一頁、長按選單不立即顯示和搜尋篩選狀態異常等問題',
      '修正搜尋結果和收藏卡片書籤狀態同步不及時的問題',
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
      'Reading settings now support line height and collapsible categories; brief and comment text is 15% larger',
      'Added a global Reduce motion mode that disables page transitions, page turns, and toolbar animations and switches reading to left-to-right pages',
      'Favorites can be sorted by reading history, update time, title, or site order, filtered by read/unread, and show totals and history',
      'Search now supports empty queries, visible filter chips, tag search, and editing filters in place',
      'Automatically download read chapters (off by default); downloads now default to the Downloaded tab, and chapter pickers mark downloaded chapters',
      'Tap body images to toggle the panel and long-press to view them; fixed last-chapter page-turn lockups and image gesture settings not applying',
      'In-app links now open native pages and shares use masi.ro short links; built-in web pages can be shared and external sites open in the system browser',
      'Added “Open masiro links in this app” in Android settings',
      'WebDAV scope switches save immediately, and sync task pages now include a settings entry',
      'Long-press forum cards to favorite/unfavorite; home novel recommendations now use work cards',
      'Favorites top tabs now follow the page continuously with an elastic indicator',
      'Windows installer supports Simplified/Traditional Chinese and uses the app icon; fixed Linux tray black screen and tray menu visibility after restoring the window',
      'Fixed losing the first favorites page beyond one page, long-press menus not appearing immediately, and search filter state issues',
      'Fixed delayed sync of bookmark state on search results and favorite cards',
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

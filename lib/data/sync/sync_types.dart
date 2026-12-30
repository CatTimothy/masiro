import 'dart:io';

import 'package:masiro/misc/platform.dart';

/// 同步在安全点被用户取消。
class SyncCanceledException implements Exception {
  const SyncCanceledException();

  @override
  String toString() => 'SyncCanceledException';
}

/// 同步模式。与 VeneraX 的 WebdavSyncMode 对齐。
enum WebDavSyncMode {
  /// 修改后 15 秒防抖上传，最长 30 秒结算。
  realtime,

  /// 修改先记账，最多 30 分钟合并上传一次。
  dataSaver,

  /// 只有用户点击同步才执行。
  manual,
}

/// 备份保留策略。
enum WebDavRetentionMode {
  /// 所有平台都使用同一个数量；每个平台各自保留该数量。
  allPlatforms,

  /// 每个平台分别设置数量。
  perPlatform,
}

/// 同步数据的分类。默认关闭的只有 accounts / fonts / paper。
enum SyncCategory {
  appSettings,
  readerSettings,
  progress,
  readingHistory,
  searchHistory,
  accounts,
  fonts,
  paper,
}

extension SyncCategoryInfo on SyncCategory {
  String get wireName => name;

  bool get defaultEnabled => switch (this) {
        SyncCategory.accounts ||
        SyncCategory.fonts ||
        SyncCategory.paper =>
          false,
        _ => true,
      };
}

/// 按文件内容、文件名识别平台。平台名沿用 VeneraX 的短标签。
enum SyncPlatform {
  android,
  ios,
  windows,
  macos,
  linux,
  ohos,
  unknown,
}

extension SyncPlatformInfo on SyncPlatform {
  String get wireName => switch (this) {
        SyncPlatform.android => 'android',
        SyncPlatform.ios => 'ios',
        SyncPlatform.windows => 'win',
        SyncPlatform.macos => 'macos',
        SyncPlatform.linux => 'linux',
        SyncPlatform.ohos => 'ohos',
        SyncPlatform.unknown => 'unknown',
      };

  static SyncPlatform fromWireName(String? value) {
    for (final platform in SyncPlatform.values) {
      if (platform.wireName == value) {
        return platform;
      }
    }
    return SyncPlatform.unknown;
  }
}

/// 当前设备平台。应用只在 Android / iOS / 桌面 / 鸿蒙运行。
SyncPlatform currentSyncPlatform() {
  if (isOhos) {
    return SyncPlatform.ohos;
  }
  if (Platform.isAndroid) {
    return SyncPlatform.android;
  }
  if (Platform.isIOS) {
    return SyncPlatform.ios;
  }
  if (Platform.isWindows) {
    return SyncPlatform.windows;
  }
  if (Platform.isMacOS) {
    return SyncPlatform.macos;
  }
  if (Platform.isLinux) {
    return SyncPlatform.linux;
  }
  return SyncPlatform.unknown;
}

/// 设置里由本机自行维护、不应通过 WebDAV 同步的键。
const Set<String> deviceLocalPreferenceKeys = <String>{
  'version',
  'last_update_check',
  'last_auto_sign_in',
  'home_tab_index',
  'reader_font_scale_v1_migrated',
  // 墨水屏会自动打开无动画模式：不同步给手机，也不被手机的值覆盖。
  'reduce_motion',
  'notice_push_app_foreground',
  'notice_background_keepalive',
  'desktop_autostart',
  'desktop_close_action',
  'desktop_close_remember',
  'reader_eink_page_flash',
  'update_popup_last_version',
  'update_popup_dont_remind',
  'system_library_dont_remind',
};

/// 消息历史是设备本地缓存，跟原站 localStorage 一样不随 WebDAV 跨设备同步。
const List<String> deviceLocalPreferencePrefixes = <String>[
  'novel_notice_cache_v1_',
  'novel_notice_backfill_v1_',
  'notice_center_cache_v1_',
  'notice_badge_cache_v1_',
  'novel_chapter_order_v1_',
  'settings_section_collapsed_v1_',
  // 书名/封面缓存可由详情接口重建，不参与跨设备同步。
  'novel_meta_v2_',
  // 通知去重状态是本机处理进度，同步会让另一台设备漏推；前台标记也是运行时状态。
  'notice_push_state_v1_',
  // 首页板块/随机推荐的本地快照；内容由每次首页校验更新，不跨设备同步。
  'home_page_cache_v1_',
  // 收藏页/更多资料的本地快照；只在本机缓存并后台校验。
  'favorites_page_cache_v1_',
  'profile_page_cache_v1_',
  // 站点表单 HTML（阅读设置、新增表单）的本机快速显示缓存。
  'site_form_cache_v1_',
  // 图片缓存最后查看时间与上次自动清理时间；只在本机有效。
  'image_cache_usage_v1',
  'image_cache_last_clean_v1',
  'forum_list_page_cache_v1_',
  'forum_list_page_cache_v2_',
  // 论坛收藏（论坛/帖子）的本地快照。
  'post_collection_cache_v1_',
  // 论坛帖子点赞的本机状态；站点页面不总是反映已赞状态。
  'forum_post_liked_v1_',
  'forum_post_like_count_v1_',
  // 消息中心的系统/回复未读种子和本机打开记录；只影响本机筛选。
  'notice_unread_state_v1_',
  // 鸿蒙后台保护的设备开关；由宿主持久化，不跨设备同步。
  'ohos_background_',
  // 评论/发帖/编辑的输入草稿；只在本机恢复。
  'draft_v1_',
];

/// Message-center data caches. These are device-local and must not enter
/// WebDAV or local backups.
const List<String> noticeCachePreferencePrefixes = <String>[
  'novel_notice_cache_v1_',
  'novel_notice_backfill_v1_',
  'notice_center_cache_v1_',
  'notice_badge_cache_v1_',
  'notice_unread_state_v1_',
];

bool isNoticeCachePreferenceKey(String key) =>
    noticeCachePreferencePrefixes.any(key.startsWith);

/// Device-specific settings that should not be carried into backups.
const Set<String> localBackupExcludedPreferenceKeys = <String>{
  'notice_background_keepalive',
  'desktop_autostart',
  'desktop_close_action',
  'desktop_close_remember',
  'reader_eink_page_flash',
  'update_popup_last_version',
  'update_popup_dont_remind',
  'system_library_dont_remind',
};

const List<String> localBackupExcludedPreferencePrefixes = <String>[
  'settings_section_collapsed_v1_',
  // 后台保活是设备能力开关，不跟随本地备份迁移。
  'ohos_background_',
];

bool isLocalBackupExcludedPreferenceKey(String key) =>
    isNoticeCachePreferenceKey(key) ||
    localBackupExcludedPreferenceKeys.contains(key) ||
    localBackupExcludedPreferencePrefixes.any(key.startsWith);

/// WebDAV 配置和同步密码头都不进入同步快照。
const String webDavPreferencePrefix = 'webdav_';

bool isDeviceLocalPreferenceKey(String key) {
  return key.startsWith(webDavPreferencePrefix) ||
      deviceLocalPreferencePrefixes.any(key.startsWith) ||
      deviceLocalPreferenceKeys.contains(key);
}

/// 把一个 SharedPreferences key 划分到同步分类。
///
/// 返回 null 表示设备本地数据，不能进 WebDAV 快照。
SyncCategory? syncCategoryForPreferenceKey(String key) {
  if (isDeviceLocalPreferenceKey(key)) {
    return null;
  }
  if (key == 'reading_history' || key.startsWith('open_history_v2_')) {
    return SyncCategory.readingHistory;
  }
  if (key.startsWith('reading_records_v2_')) {
    return SyncCategory.progress;
  }
  if (key == 'search_history') {
    return SyncCategory.searchHistory;
  }
  if (key.startsWith('last_read_chapter_') ||
      key.startsWith('reader_liked_')) {
    return SyncCategory.progress;
  }
  if (key == 'reader_font_file' ||
      key == 'reader_font_family' ||
      key == 'ui_font_file' ||
      key == 'ui_font_family') {
    return SyncCategory.fonts;
  }
  if (key.startsWith('reader_paper_') || key.startsWith('reader_text_')) {
    return SyncCategory.paper;
  }
  if (key.startsWith('reader_') ||
      key == 'auto_next_chapter' ||
      key.startsWith('volume_keys')) {
    return SyncCategory.readerSettings;
  }
  // 未列出的普通偏好归入应用设置；以后新增设置时默认参与同步。
  return SyncCategory.appSettings;
}

/// 运行环境会改写、但由同步服务自己维护的偏好前缀。
const List<String> webDavLocalStatePreferencePrefixes = <String>[
  'webdav_',
];

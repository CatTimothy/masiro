import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:masiro/data/repository/model/favorites_order.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/data/sync/sync_events.dart';
import 'package:masiro/misc/home_quick_menu_ids.dart';
import 'package:masiro/misc/home_tab_notifier.dart';
import 'package:masiro/misc/reader_paper.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Keys
const _versionKey = 'version';
const _languageKey = 'language';
const _initialRouteKey = 'initialRoute';

/// 启动页的可选项。值直接复用路由路径，避免多一层映射。
class InitialRouteOptions {
  static const home = '/home';
  static const favorites = '/favorites';
  static const more = '/more';

  static const all = <String>[home, favorites, more];

  /// 默认落地首页。
  static const defaultValue = home;

  /// 把非法的历史值收敛到默认值。
  static String normalize(String? value) {
    if (value == null || !all.contains(value)) {
      return defaultValue;
    }
    return value;
  }
}

// Represents the current version of the shared preferences data
const _currentVersion = 10;

/// Manages all the shared preferences data used by the application
class PreferencesRepository {
  static bool _initialized = false;
  static late final SharedPreferences _prefs;

  static Future<void> init() async {
    if (_initialized) {
      return;
    }

    _initialized = true;
    _prefs = await _loadPrefs();
    try {
      // Save current version
      await _setInt(_versionKey, _currentVersion);
    } catch (error) {
      debugPrint('写入版本号失败: $error');
    }
  }

  PreferencesRepository();

  /// 插件不可用时用内存实现兜底（本次运行不持久化），避免应用起不来。
  static Future<SharedPreferences> _loadPrefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (error) {
      debugPrint('SharedPreferences 不可用，改用内存实现: $error');
      // 该 API 标注为测试用，但它是唯一能在缺少原生插件时切换到内存实现的入口；
      // 只在插件缺失的降级路径上调用，正常设备不会走到这里。
      // ignore: invalid_use_of_visible_for_testing_member
      SharedPreferences.setMockInitialValues({});
      return SharedPreferences.getInstance();
    }
  }

  static Future<void> _setBool(String key, bool value) async {
    await _prefs.setBool(key, value);
    SyncEvents.instance.preferenceChanged(key);
  }

  static Future<void> _setInt(String key, int value) async {
    await _prefs.setInt(key, value);
    SyncEvents.instance.preferenceChanged(key);
  }

  static Future<void> _setDouble(String key, double value) async {
    await _prefs.setDouble(key, value);
    SyncEvents.instance.preferenceChanged(key);
  }

  static Future<void> _setString(String key, String value) async {
    await _prefs.setString(key, value);
    SyncEvents.instance.preferenceChanged(key);
  }

  static Future<void> _setStringList(String key, List<String> value) async {
    await _prefs.setStringList(key, value);
    SyncEvents.instance.preferenceChanged(key);
  }

  static Future<void> _remove(String key) async {
    await _prefs.remove(key);
    SyncEvents.instance.preferenceChanged(key);
  }

  // ---- 阅读设置 ----
  static const _readerDirectionKey = 'reader_direction';
  static const _readerDirectionPerNovelPrefix = 'reader_direction_';
  static const _autoNextChapterKey = 'auto_next_chapter';

  /// 全局阅读方向；没设置过时，无动画模式默认左右翻页，其余上下滚动。
  String get readerDirection =>
      _prefs.getString(_readerDirectionKey) ??
      (reduceMotion
          ? ReaderDirection.horizontalLtr.name
          : ReaderDirection.vertical.name);

  Future<void> setReaderDirection(String value) async {
    await _setString(_readerDirectionKey, value);
  }

  /// 某本书单独设置的阅读方向；未设置时返回 null。
  String? readerDirectionForNovel(int novelId) =>
      _prefs.getString('$_readerDirectionPerNovelPrefix$novelId');

  /// 传 null 表示清除该书的单独设置（回到全局）。
  Future<void> setReaderDirectionForNovel(int novelId, String? value) async {
    final key = '$_readerDirectionPerNovelPrefix$novelId';
    if (value == null) {
      await _remove(key);
    } else {
      await _setString(key, value);
    }
  }

  /// 读取全部阅读设置；传 [novelId] 时优先用该作品单独设置的方向。
  ReaderSettings loadReaderSettings({int? novelId}) {
    final novelDirection =
        novelId == null ? null : readerDirectionForNovel(novelId);
    return ReaderSettings(
      direction: ReaderDirection.fromName(novelDirection ?? readerDirection),
      perNovel: novelDirection != null,
      autoNextChapter: autoNextChapter,
      autoDownloadRead: autoDownloadRead,
      longPressImage: longPressImage,
      lineHeight: readerLineHeight,
      horizontalMargin: readerMarginH,
      verticalMargin: readerMarginV,
      volumeKeysPageTurn: volumeKeysPageTurn,
      showOriginalBlank: showOriginalBlank,
      firstLineIndent: firstLineIndent,
      showChapterActions: showChapterActions,
      showEndComments: showEndComments,
      allowTextSelection: allowTextSelection,
      pageTurn: ReaderPageTurn.fromName(readerPageTurn),
      verticalWriting: readerVerticalWriting,
    );
  }

  /// 保存阅读设置，只写与 [previous] 不同的项（避免多余的同步任务）。
  Future<void> saveReaderSettings(
    ReaderSettings next, {
    required ReaderSettings previous,
    int? novelId,
  }) async {
    if (next.direction != previous.direction ||
        next.perNovel != previous.perNovel) {
      if (novelId != null && next.perNovel) {
        await setReaderDirectionForNovel(novelId, next.direction.name);
      } else {
        if (novelId != null) {
          await setReaderDirectionForNovel(novelId, null);
        }
        await setReaderDirection(next.direction.name);
      }
    }
    if (next.autoDownloadRead != previous.autoDownloadRead) {
      await setAutoDownloadRead(next.autoDownloadRead);
    }
    if (next.longPressImage != previous.longPressImage) {
      await setLongPressImage(next.longPressImage);
    }
    if (next.lineHeight != previous.lineHeight) {
      await setReaderLineHeight(next.lineHeight);
    }
    if (next.horizontalMargin != previous.horizontalMargin) {
      await setReaderMarginH(next.horizontalMargin);
    }
    if (next.verticalMargin != previous.verticalMargin) {
      await setReaderMarginV(next.verticalMargin);
    }
    if (next.pageTurn != previous.pageTurn) {
      await setReaderPageTurn(next.pageTurn.name);
    }
    if (next.verticalWriting != previous.verticalWriting) {
      await setReaderVerticalWriting(next.verticalWriting);
    }
    if (next.autoNextChapter != previous.autoNextChapter) {
      await setAutoNextChapter(next.autoNextChapter);
    }
    if (next.volumeKeysPageTurn != previous.volumeKeysPageTurn) {
      await setVolumeKeysPageTurn(next.volumeKeysPageTurn);
    }
    if (next.showOriginalBlank != previous.showOriginalBlank) {
      await setShowOriginalBlank(next.showOriginalBlank);
    }
    if (next.firstLineIndent != previous.firstLineIndent) {
      await setFirstLineIndent(next.firstLineIndent);
    }
    if (next.showChapterActions != previous.showChapterActions) {
      await setShowChapterActions(next.showChapterActions);
    }
    if (next.showEndComments != previous.showEndComments) {
      await setShowEndComments(next.showEndComments);
    }
    if (next.allowTextSelection != previous.allowTextSelection) {
      await setAllowTextSelection(next.allowTextSelection);
    }
  }

  static const _autoDownloadReadKey = 'reader_auto_download_read';

  /// 打开章节时自动存成离线章节：默认开启。
  bool get autoDownloadRead => _prefs.getBool(_autoDownloadReadKey) ?? true;

  Future<void> setAutoDownloadRead(bool value) async {
    await _setBool(_autoDownloadReadKey, value);
  }

  static const _readerLongPressImageKey = 'reader_long_press_image';

  /// 长按图片全屏查看：默认开启。
  bool get longPressImage => _prefs.getBool(_readerLongPressImageKey) ?? true;

  Future<void> setLongPressImage(bool value) async {
    await _setBool(_readerLongPressImageKey, value);
  }

  static const _readerLineHeightKey = 'reader_line_height';

  /// 正文行高（字号的倍数）。
  double get readerLineHeight =>
      _prefs.getDouble(_readerLineHeightKey) ?? readerDefaultLineHeight;

  Future<void> setReaderLineHeight(double value) async {
    await _setDouble(_readerLineHeightKey, value);
  }

  static const _readerMarginHKey = 'reader_margin_h';
  static const _readerMarginVKey = 'reader_margin_v';

  double get readerMarginH => _prefs.getDouble(_readerMarginHKey) ?? 20;

  Future<void> setReaderMarginH(double value) async {
    await _setDouble(_readerMarginHKey, value);
  }

  double get readerMarginV => _prefs.getDouble(_readerMarginVKey) ?? 12;

  static const _volumeKeysKey = 'volume_keys_page_turn';

  /// 音量键翻页：默认开启。
  bool get volumeKeysPageTurn => _prefs.getBool(_volumeKeysKey) ?? true;

  Future<void> setVolumeKeysPageTurn(bool value) async {
    await _setBool(_volumeKeysKey, value);
  }

  static const _showOriginalBlankKey = 'reader_show_original_blank';

  /// 显示原文空行：默认关闭（站点原文段落间普遍带一个空行）。
  bool get showOriginalBlank =>
      _prefs.getBool(_showOriginalBlankKey) ?? false;

  Future<void> setShowOriginalBlank(bool value) async {
    await _setBool(_showOriginalBlankKey, value);
  }

  static const _firstLineIndentKey = 'reader_first_line_indent';

  /// 首行缩进：默认开启。
  bool get firstLineIndent => _prefs.getBool(_firstLineIndentKey) ?? true;

  Future<void> setFirstLineIndent(bool value) async {
    await _setBool(_firstLineIndentKey, value);
  }

  static const _readerFontScaleMigratedKey = 'reader_font_scale_v1_migrated';

  /// 阅读字号归一化只做一次；手机也会标记，避免备份回来时被误除。
  bool get readerFontScaleMigrated =>
      _prefs.getBool(_readerFontScaleMigratedKey) ?? false;

  Future<void> setReaderFontScaleMigrated(bool value) async {
    await _setBool(_readerFontScaleMigratedKey, value);
  }

  static const _verticalWritingKey = 'reader_vertical_writing';

  /// 左右翻页时文字直排：默认关闭。
  bool get readerVerticalWriting =>
      _prefs.getBool(_verticalWritingKey) ?? false;

  Future<void> setReaderVerticalWriting(bool value) async {
    await _setBool(_verticalWritingKey, value);
  }

  static const _pageTurnKey = 'reader_page_turn';

  /// 左右翻页动画：默认无动画。
  String get readerPageTurn => _prefs.getString(_pageTurnKey) ?? 'none';

  Future<void> setReaderPageTurn(String value) async {
    await _setString(_pageTurnKey, value);
  }

  // ---- 阅读页纸张（背景） ----
  static const _readerPaperModeKey = 'reader_paper_mode';
  static const _readerPaperColorKey = 'reader_paper_color';
  static const _readerPaperBuiltinKey = 'reader_paper_builtin';
  static const _readerPaperImageKey = 'reader_paper_image';
  static const _readerPaperFitKey = 'reader_paper_fit';
  static const _readerPaperFixedTurnBackgroundKey =
      'reader_paper_fixed_turn_background';
  static const _readerPaperDarkKey = 'reader_paper_dark';
  static const _readerTextAutoColorKey = 'reader_text_auto_color';
  static const _readerTextColorKey = 'reader_text_color';

  String get readerPaperMode =>
      _prefs.getString(_readerPaperModeKey) ?? 'theme';



  Future<void> setUiFontFamily(String value) async {
    await _setString('ui_font_family', value);
    readerPaperRevision.value++;
  }

  String get uiFontFamily =>
      _prefs.getString('ui_font_family') ?? 'system';

  Future<void> setUiFontFilePath(String? value) async {
    if (value == null) {
      await _remove('ui_font_file');
    } else {
      await _setString('ui_font_file', value);
    }
    readerPaperRevision.value++;
  }

  String? get uiFontFilePath => _prefs.getString('ui_font_file');

  Future<void> setReaderFontFamily(String value) async {
    await _setString('reader_font_family', value);
    readerPaperRevision.value++;
  }

  String get readerFontFamily =>
      _prefs.getString('reader_font_family') ?? 'system';

  Future<void> setReaderFontFilePath(String? value) async {
    if (value == null) {
      await _remove('reader_font_file');
    } else {
      await _setString('reader_font_file', value);
    }
    readerPaperRevision.value++;
  }

  String? get readerFontFilePath => _prefs.getString('reader_font_file');

  Future<void> setReaderPaperMode(String value) async {
    await _setString(_readerPaperModeKey, value);
    readerPaperRevision.value++;
  }

  /// 纸张纯色（ARGB）。
  int get readerPaperColor =>
      _prefs.getInt(_readerPaperColorKey) ?? 0xFFF3DDB3;

  Future<void> setReaderPaperColor(int value) async {
    await _setInt(_readerPaperColorKey, value);
    readerPaperRevision.value++;
  }

  String get readerPaperBuiltin =>
      _prefs.getString(_readerPaperBuiltinKey) ?? 'vine_yellow';

  Future<void> setReaderPaperBuiltin(String value) async {
    await _setString(_readerPaperBuiltinKey, value);
    readerPaperRevision.value++;
  }

  String? get readerPaperImage => _prefs.getString(_readerPaperImageKey);

  Future<void> setReaderPaperImage(String? value) async {
    if (value == null) {
      await _remove(_readerPaperImageKey);
    } else {
      await _setString(_readerPaperImageKey, value);
    }
    readerPaperRevision.value++;
  }

  String get readerPaperFit => _prefs.getString(_readerPaperFitKey) ?? 'crop';

  Future<void> setReaderPaperFit(String value) async {
    await _setString(_readerPaperFitKey, value);
    readerPaperRevision.value++;
  }

  bool get readerPaperFixedTurnBackground =>
      _prefs.getBool(_readerPaperFixedTurnBackgroundKey) ?? false;

  Future<void> setReaderPaperFixedTurnBackground(bool value) async {
    await _setBool(_readerPaperFixedTurnBackgroundKey, value);
    readerPaperRevision.value++;
  }

  bool get readerPaperDark => _prefs.getBool(_readerPaperDarkKey) ?? false;

  Future<void> setReaderPaperDark(bool value) async {
    await _setBool(_readerPaperDarkKey, value);
    readerPaperRevision.value++;
  }

  bool get readerTextAutoColor =>
      _prefs.getBool(_readerTextAutoColorKey) ?? true;

  Future<void> setTextAutoColor(bool value) async {
    await _setBool(_readerTextAutoColorKey, value);
    readerPaperRevision.value++;
  }

  int get readerTextColor => _prefs.getInt(_readerTextColorKey) ?? 0xFF1F1F1F;

  static const _paperLetterboxKey = 'reader_paper_letterbox';
  static const _paperBlurKey = 'reader_paper_blur';
  static const _paperGrayKey = 'reader_paper_grayscale';
  static const _paperImageDarkKey = 'reader_paper_image_dark';
  static const _paperImageColorKey = 'reader_paper_image_color';

  int get readerPaperLetterbox =>
      _prefs.getInt(_paperLetterboxKey) ?? 0xFFF3DDB3;

  Future<void> setReaderPaperLetterbox(int value) async {
    await _setInt(_paperLetterboxKey, value);
    readerPaperRevision.value++;
  }

  double get readerPaperBlur => _prefs.getDouble(_paperBlurKey) ?? 0;

  Future<void> setReaderPaperBlur(double value) async {
    await _setDouble(_paperBlurKey, value);
    readerPaperRevision.value++;
  }

  double get readerPaperGrayscale => _prefs.getDouble(_paperGrayKey) ?? 0;

  Future<void> setReaderPaperGrayscale(double value) async {
    await _setDouble(_paperGrayKey, value);
    readerPaperRevision.value++;
  }

  bool get readerPaperImageDark =>
      _prefs.getBool(_paperImageDarkKey) ?? false;

  Future<void> setReaderPaperImageDark(bool value) async {
    await _setBool(_paperImageDarkKey, value);
    readerPaperRevision.value++;
  }

  int get readerPaperImageColor =>
      _prefs.getInt(_paperImageColorKey) ?? 0xFF17171B;

  Future<void> setReaderPaperImageColor(int value) async {
    await _setInt(_paperImageColorKey, value);
    readerPaperRevision.value++;
  }

  Future<void> setTextColor(int value) async {
    await _setInt(_readerTextColorKey, value);
    readerPaperRevision.value++;
  }

  static const _likedChapterPrefix = 'reader_liked_';

  /// 某章是否已点赞（站点页面不反映点赞状态，只能本地记）。
  bool isChapterLiked(int chapterId) =>
      _prefs.getBool('$_likedChapterPrefix$chapterId') ?? false;

  Future<void> setChapterLiked(int chapterId, bool liked) async {
    await _setBool('$_likedChapterPrefix$chapterId', liked);
  }

  static const _forumPostLikedPrefix = 'forum_post_liked_v1_';
  static const _forumPostLikeCountPrefix = 'forum_post_like_count_v1_';

  /// 论坛帖子站点页面不总是反映已赞状态，按账号在本地记住。
  bool? forumPostLiked(int userId, int postId) {
    if (userId <= 0 || postId <= 0) {
      return null;
    }
    return _prefs.getBool('$_forumPostLikedPrefix${userId}_$postId');
  }

  int? forumPostLikeCount(int userId, int postId) {
    if (userId <= 0 || postId <= 0) {
      return null;
    }
    return _prefs.getInt('$_forumPostLikeCountPrefix${userId}_$postId');
  }

  Future<void> setForumPostLike(
    int userId,
    int postId, {
    required bool liked,
    int? count,
  }) async {
    if (userId <= 0 || postId <= 0) {
      return;
    }
    await _setBool('$_forumPostLikedPrefix${userId}_$postId', liked);
    if (count != null) {
      await _setInt('$_forumPostLikeCountPrefix${userId}_$postId', count);
    }
  }

  static const _zhVariantKey = 'zh_variant';

  /// 简繁转换：none / simplified / traditional（默认不转换）。
  String get zhVariant => _prefs.getString(_zhVariantKey) ?? 'none';

  Future<void> setZhVariant(String value) async {
    await _setString(_zhVariantKey, value);
  }

  static const _novelDetailCoverBackgroundKey =
      'novel_detail_cover_background';

  /// 小说详情页顶部封面背景（默认开启）。
  bool get novelDetailCoverBackground =>
      _prefs.getBool(_novelDetailCoverBackgroundKey) ?? true;

  Future<void> setNovelDetailCoverBackground(bool value) async {
    await _setBool(_novelDetailCoverBackgroundKey, value);
  }

  static const _novelDetailBackgroundTopKey =
      'novel_detail_cover_background_extend_top';

  /// 详情页封面背景延伸到状态栏和顶栏（默认关闭）。
  bool get novelDetailBackgroundTop =>
      _prefs.getBool(_novelDetailBackgroundTopKey) ?? false;

  Future<void> setNovelDetailBackgroundTop(bool value) async {
    await _setBool(_novelDetailBackgroundTopKey, value);
  }

  static const _novelChapterOrderPrefix = 'novel_chapter_order_v1_';

  /// 章节列表是否按倒序展示；按小说记忆。
  bool novelChapterOrderReversed(int novelId) =>
      _prefs.getBool('$_novelChapterOrderPrefix$novelId') ?? false;

  Future<void> setNovelChapterOrderReversed(int novelId, bool value) async {
    await _setBool('$_novelChapterOrderPrefix$novelId', value);
  }

  static const _einkPageFlashKey = 'reader_eink_page_flash';

  /// 电子书翻页时全屏闪烁；设备本地设置，默认关闭。
  bool get einkPageFlash => _prefs.getBool(_einkPageFlashKey) ?? false;

  Future<void> setEinkPageFlash(bool value) async {
    await _setBool(_einkPageFlashKey, value);
  }

  static const _updatePopupLastVersionKey = 'update_popup_last_version';
  static const _updatePopupDontRemindKey = 'update_popup_dont_remind';

  /// 最后一次显示更新内容弹窗的版本；设备本地。
  String? get updatePopupLastVersion =>
      _prefs.getString(_updatePopupLastVersionKey);

  Future<void> setUpdatePopupLastVersion(String version) async {
    await _setString(_updatePopupLastVersionKey, version);
  }

  /// 是否已勾选「之后不再提醒」；设备本地。
  bool get updatePopupDontRemind =>
      _prefs.getBool(_updatePopupDontRemindKey) ?? false;

  Future<void> setUpdatePopupDontRemind(bool value) async {
    await _setBool(_updatePopupDontRemindKey, value);
  }

  static const _systemLibraryDontRemindKey = 'system_library_dont_remind';

  /// 启动时不再提醒缺少系统库；设备本地。
  bool get systemLibraryDontRemind =>
      _prefs.getBool(_systemLibraryDontRemindKey) ?? false;

  Future<void> setSystemLibraryDontRemind(bool value) async {
    await _setBool(_systemLibraryDontRemindKey, value);
  }

  static const _settingsSectionCollapsedPrefix =
      'settings_section_collapsed_v1_';

  /// 设置页分类是否收起；null 表示尚未保存过。
  bool? settingsSectionCollapsed(String id) {
    final key = '$_settingsSectionCollapsedPrefix$id';
    return _prefs.containsKey(key) ? _prefs.getBool(key) : null;
  }

  Future<void> setSettingsSectionCollapsed(String id, bool collapsed) async {
    await _setBool('$_settingsSectionCollapsedPrefix$id', collapsed);
  }

  static const _briefLinkInAppKey = 'novel_brief_link_in_app';

  /// 简介里的链接是否用应用内 WebView 打开（默认用系统浏览器）。
  bool get briefLinkInApp => _prefs.getBool(_briefLinkInAppKey) ?? false;

  Future<void> setBriefLinkInApp(bool value) async {
    await _setBool(_briefLinkInAppKey, value);
  }

  static const _favoritesSortKey = 'favorites_sort';
  static const _favoritesFilterKey = 'favorites_filter';
  static const _favoritesViewKey = 'favorites_view';

  /// 小说收藏的排序方式：默认按阅读记录。
  FavoritesSort get favoritesSort =>
      FavoritesSort.fromName(_prefs.getString(_favoritesSortKey));

  Future<void> setFavoritesSort(FavoritesSort value) async {
    await _setString(_favoritesSortKey, value.name);
  }

  FavoritesFilter get favoritesFilter =>
      FavoritesFilter.fromName(_prefs.getString(_favoritesFilterKey));

  Future<void> setFavoritesFilter(FavoritesFilter value) async {
    await _setString(_favoritesFilterKey, value.name);
  }

  FavoritesView get favoritesView =>
      FavoritesView.fromName(_prefs.getString(_favoritesViewKey));

  Future<void> setFavoritesView(FavoritesView value) async {
    await _setString(_favoritesViewKey, value.name);
  }

  static const _hideR17Key = 'hide_r17';

  /// 屏蔽 R17 作品：默认开启。
  bool get hideR17 => _prefs.getBool(_hideR17Key) ?? true;

  Future<void> setHideR17(bool value) async {
    await _setBool(_hideR17Key, value);
  }

  static const _showChapterActionsKey = 'reader_chapter_actions';
  static const _allowTextSelectionKey = 'reader_text_selection';
  static const _chapterActionsXKey = 'reader_chapter_actions_x';
  static const _chapterActionsYKey = 'reader_chapter_actions_y';

  /// 阅读页悬浮按钮（点赞/分享/打赏），默认开启。
  bool get showChapterActions =>
      _prefs.getBool(_showChapterActionsKey) ?? true;

  Future<void> setShowChapterActions(bool value) async {
    await _setBool(_showChapterActionsKey, value);
  }

  static const _showEndCommentsKey = 'reader_end_comments';

  /// 每章最后显示评论区，默认开启。
  bool get showEndComments => _prefs.getBool(_showEndCommentsKey) ?? true;

  Future<void> setShowEndComments(bool value) async {
    await _setBool(_showEndCommentsKey, value);
  }

  /// 长按文字复制，默认关闭。
  bool get allowTextSelection =>
      _prefs.getBool(_allowTextSelectionKey) ?? true;

  Future<void> setAllowTextSelection(bool value) async {
    await _setBool(_allowTextSelectionKey, value);
  }

  /// 位置记录的版本：3 起才是「距右下角像素」（旧版归一化坐标旋转会跑位）。
  static const _chapterActionsVersionKey = 'reader_chapter_actions_pos_v';
  static const _chapterActionsVersion = 3;

  /// 悬浮按钮位置：按钮右下角到屏幕右下角的像素距离。
  /// null 表示没拖过，用默认位置。
  ({double right, double bottom})? get chapterActionsPosition {
    final version = _prefs.getInt(_chapterActionsVersionKey) ?? 0;
    if (version < _chapterActionsVersion) {
      return null;
    }
    final x = _prefs.getDouble(_chapterActionsXKey);
    final y = _prefs.getDouble(_chapterActionsYKey);
    if (x == null || y == null) {
      return null;
    }
    return (right: x, bottom: y);
  }

  Future<void> setChapterActionsPosition({
    required double right,
    required double bottom,
  }) async {
    await _setDouble(_chapterActionsXKey, right);
    await _setDouble(_chapterActionsYKey, bottom);
    await _setInt(_chapterActionsVersionKey, _chapterActionsVersion);
  }

  Future<void> setReaderMarginV(double value) async {
    await _setDouble(_readerMarginVKey, value);
  }

  /// 连续翻章：读到章节末尾/开头继续翻时自动进下一章/上一章。
  bool get autoNextChapter => _prefs.getBool(_autoNextChapterKey) ?? true;

  Future<void> setAutoNextChapter(bool value) async {
    await _setBool(_autoNextChapterKey, value);
  }

  String get language => _prefs.getString(_languageKey) ?? 'system';

  Future<void> setLanguage(String value) async {
    await _setString(_languageKey, value);
  }

  static const _searchHistoryKey = 'search_history';
  static const _searchHistoryLimit = 20;

  /// 搜索历史（最近在前）。
  ///
  /// 兼容两种历史数据：正常的 `List<String>`，以及早期/导入备份时存成
  /// JSON 字符串的形态（直接 getStringList 会抛类型错误，搜索页白屏）。
  List<String> get searchHistory => _readStringList(_searchHistoryKey);

  List<String> _readStringList(String key) {
    try {
      return _prefs.getStringList(key) ?? const [];
    } catch (_) {
      final raw = _prefs.getString(key);
      if (raw == null || raw.isEmpty) {
        return const [];
      }
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return [for (final item in decoded) '$item'];
        }
      } catch (_) {
        // 不是合法 JSON（例如备份里是 List.toString() 的 "[a, b]"）：
        // 去掉方括号后按逗号拆开。
        if (raw.startsWith('[') && raw.endsWith(']')) {
          final inner = raw.substring(1, raw.length - 1).trim();
          if (inner.isEmpty) {
            return const [];
          }
          return [
            for (final item in inner.split(','))
              if (item.trim().isNotEmpty)
                item.trim().replaceAll('"', '').replaceAll("'", ''),
          ];
        }
      }
      return [for (final item in raw.split('||')) if (item.isNotEmpty) item];
    }
  }

  /// 记录一次搜索：去重后插入最前，最多保留 20 条。
  Future<void> addSearchHistory(String keyword) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final history = List<String>.of(searchHistory)..remove(trimmed);
    history.insert(0, trimmed);
    if (history.length > _searchHistoryLimit) {
      history.removeRange(_searchHistoryLimit, history.length);
    }
    await _setStringList(_searchHistoryKey, history);
  }

  Future<void> removeSearchHistory(String keyword) async {
    final history = List<String>.of(searchHistory)..remove(keyword);
    await _setStringList(_searchHistoryKey, history);
  }

  Future<void> clearSearchHistory() async {
    await _remove(_searchHistoryKey);
  }

  static const _homeRefreshKey = 'home_refresh_minutes';
  static const _rememberHomeTabKey = 'remember_home_tab';
  static const _restoreHomeTabOnLaunchKey = 'restore_home_tab_on_launch';
  static const _lastAutoSignInKey = 'last_auto_sign_in';
  static const _historyKey = 'reading_history';
  static const _autoCleanImageCacheKey = 'auto_clean_image_cache';
  static const _autoCleanImageCacheSecondsKey =
      'auto_clean_image_cache_seconds';
  static const _keepAvatarCacheKey = 'keep_avatar_cache_on_auto_clean';

  /// 自动清理图片缓存：默认开启，默认 7 天。
  bool get autoCleanImageCache =>
      _prefs.getBool(_autoCleanImageCacheKey) ?? true;

  Future<void> setAutoCleanImageCache(bool value) async {
    await _setBool(_autoCleanImageCacheKey, value);
  }

  int get autoCleanImageCacheSeconds =>
      _prefs.getInt(_autoCleanImageCacheSecondsKey) ?? 7 * 24 * 60 * 60;

  Future<void> setAutoCleanImageCacheSeconds(int value) async {
    await _setInt(_autoCleanImageCacheSecondsKey, value);
  }

  /// 自动清理图片缓存时是否保留头像缓存（默认保留，头像单独清理）。
  bool get keepAvatarCacheOnAutoClean =>
      _prefs.getBool(_keepAvatarCacheKey) ?? true;

  Future<void> setKeepAvatarCacheOnAutoClean(bool value) async {
    await _setBool(_keepAvatarCacheKey, value);
  }

  static const _autoSignInKey = 'auto_sign_in';
  static const _autoCheckUpdateKey = 'auto_check_update';
  static const _doubleBackKey = 'double_back_to_exit';
  static const _reduceMotionKey = 'reduce_motion';
  static const _homeTabIndexKey = 'home_tab_index';
  static const _homeTabIdKey = 'home_tab_id';
  static const _homeQuickMenuKey = 'home_quick_menu_v1';

  /// 是否「连按两次返回才退出」（默认开启）。
  bool get doubleBackToExit => _prefs.getBool(_doubleBackKey) ?? true;

  Future<void> setDoubleBackToExit(bool value) async {
    await _setBool(_doubleBackKey, value);
  }

  /// 无动画模式：关闭页面转场、翻页、工具栏滑入等动画（默认关闭）。
  bool get reduceMotion => _prefs.getBool(_reduceMotionKey) ?? false;

  /// 是否已经有明确的无动画设置（用户改过，或墨水屏自动开启过）。
  bool get hasReduceMotionPreference => _prefs.containsKey(_reduceMotionKey);

  Future<void> setReduceMotion(bool value) async {
    await _prefs.setBool(_reduceMotionKey, value);
  }

  /// 是否自动检查更新（默认开启）。
  bool get autoCheckUpdate => _prefs.getBool(_autoCheckUpdateKey) ?? true;

  Future<void> setAutoCheckUpdate(bool value) async {
    await _setBool(_autoCheckUpdateKey, value);
  }

  /// 上次自动检查更新的日期（yyyy-MM-dd）。
  String? get lastUpdateCheckDate => _prefs.getString('last_update_check');

  Future<void> setLastUpdateCheckDate(String date) async {
    await _setString('last_update_check', date);
  }

  /// 重新打开 App 时是否回到上次停留的分页（默认关闭，从第一个分页开始）。
  bool get restoreHomeTabOnLaunch =>
      _prefs.getBool(_restoreHomeTabOnLaunchKey) ?? false;

  Future<void> setRestoreHomeTabOnLaunch(bool value) async {
    await _setBool(_restoreHomeTabOnLaunchKey, value);
  }

  /// 是否启用自动签到（默认开启）。
  bool get autoSignIn => _prefs.getBool(_autoSignInKey) ?? true;

  Future<void> setAutoSignIn(bool value) async {
    await _setBool(_autoSignInKey, value);
  }

  /// 本地阅读历史（JSON 数组，最近在前，最多 50 条）。
  List<Map<String, dynamic>> get readingHistory {
    final raw = _prefs.getString(_historyKey);
    if (raw == null || raw.isEmpty) {
      return const [];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.whereType<Map<String, dynamic>>().toList();
      }
    } catch (_) {
      // 数据损坏就当空
    }
    return const [];
  }

  Future<void> addReadingHistory({
    required int novelId,
    required String title,
    required String coverUrl,
  }) async {
    final list = readingHistory
        .where((item) => item['novelId'] != novelId)
        .toList();
    list.insert(0, {
      'novelId': novelId,
      'title': title,
      'coverUrl': coverUrl,
      'readAt': DateTime.now().millisecondsSinceEpoch,
    });
    await _setString(
      _historyKey,
      jsonEncode(list.take(50).toList()),
    );
  }

  Future<void> clearReadingHistory() async {
    await _remove(_historyKey);
  }

  /// 删除单条阅读历史。
  Future<void> removeReadingHistory(int novelId) async {
    final list = readingHistory
        .where((item) => item['novelId'] != novelId)
        .toList();
    if (list.isEmpty) {
      await _remove(_historyKey);
      return;
    }
    await _setString(_historyKey, jsonEncode(list));
  }

  // ---- 每部作品的本地「上次读到」 ----
  //
  // 站点在打开 novelReading 页面时会更新服务端进度；离线下载会批量打开
  // 章节页面，从而把服务端进度改成下载章节。这里在本机记住用户真正读到的章节：
  // 下载只会在本机还没有记录时固定当前进度，不会把下载章节写进来；
  // 只有阅读页实际加载章节时才更新为新的章节。
  static const _lastReadChapterPrefix = 'last_read_chapter_';

  String _lastReadChapterKey(int userId, int novelId) =>
      '$_lastReadChapterPrefix${userId}_$novelId';

  /// 没有本机记录时返回 null，由调用方回退到服务端的 last_read_cid。
  int? lastReadChapterForNovel(int userId, int novelId) =>
      _prefs.getInt(_lastReadChapterKey(userId, novelId));

  Future<void> setLastReadChapter(
    int userId,
    int novelId,
    int chapterId,
  ) async {
    await _setInt(_lastReadChapterKey(userId, novelId), chapterId);
  }

  /// 下载前固定原有进度：只在还没有本机记录时写入，避免覆盖真实阅读进度。
  Future<void> setLastReadChapterIfAbsent(
    int userId,
    int novelId,
    int chapterId,
  ) async {
    final key = _lastReadChapterKey(userId, novelId);
    if (_prefs.containsKey(key)) {
      return;
    }
    await _setInt(key, chapterId);
  }

  /// 上次自动签到的日期（yyyy-MM-dd），用于每天只跑一次。
  String? get lastAutoSignInDate => _prefs.getString(_lastAutoSignInKey);

  Future<void> setLastAutoSignInDate(String date) async {
    await _setString(_lastAutoSignInKey, date);
  }

  /// 切回首页时是否停留在上次的子页面（默认是）。
  bool get rememberHomeTab => _prefs.getBool(_rememberHomeTabKey) ?? true;

  Future<void> setRememberHomeTab(bool value) async {
    await _setBool(_rememberHomeTabKey, value);
  }

  int get homeTabIndex => _prefs.getInt(_homeTabIndexKey) ?? 0;

  Future<void> setHomeTabIndex(int index) async {
    await _setInt(_homeTabIndexKey, index);
  }

  /// 首页当前分页的稳定标识；没有新标识时从旧下标迁移。
  String get homeTabId =>
      _prefs.getString(_homeTabIdKey) ??
      HomeTabId.fromLegacyIndex(homeTabIndex);

  Future<void> setHomeTabId(String id) async {
    await _setString(_homeTabIdKey, id);
  }

  /// 首页「发现」页快捷菜单选中的入口 ID，按显示顺序保存。
  List<String> get homeQuickMenuIds {
    final known = homeQuickMenuActionIds.toSet();
    final stored = _prefs.getStringList(_homeQuickMenuKey);
    if (stored == null) {
      return List<String>.of(defaultHomeQuickMenuIds);
    }
    return <String>[
      for (final id in stored)
        if (known.contains(id)) id,
    ];
  }

  Future<void> setHomeQuickMenuIds(List<String> ids) async {
    await _setStringList(_homeQuickMenuKey, ids);
  }

  /// 首页刷新间隔档位：-1 不刷新，0 每次都刷新，其它为分钟数。
  static const homeRefreshOptions = <int>[-1, 0, 5, 10, 30];

  static const homeRefreshDefault = 5;

  int get homeRefreshMinutes {
    final value = _prefs.getInt(_homeRefreshKey);
    return value == null || !homeRefreshOptions.contains(value)
        ? homeRefreshDefault
        : value;
  }

  Future<void> setHomeRefreshMinutes(int minutes) async {
    await _setInt(_homeRefreshKey, minutes);
  }

  /// 应用启动时进入的页面（`/home` / `/favorites` / `/more`）。
  String get initialRoute =>
      InitialRouteOptions.normalize(_prefs.getString(_initialRouteKey));

  Future<void> setInitialRoute(String value) async {
    await _setString(
      _initialRouteKey,
      InitialRouteOptions.normalize(value),
    );
  }

  // ---- 消息中心 ----
  static const _novelNoticeSeenPrefix = 'novel_notice_seen_';

  String _novelNoticeSeenKey(int userId) => '$_novelNoticeSeenPrefix$userId';

  /// 每个账号最后一次看过“小说更新”消息的时间。
  DateTime? novelNoticeSeenAtForUser(int userId) {
    final ms = _prefs.getInt(_novelNoticeSeenKey(userId));
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> setNovelNoticeSeenAtForUser(
    int userId,
    DateTime? time,
  ) async {
    final key = _novelNoticeSeenKey(userId);
    if (time == null) {
      await _remove(key);
      return;
    }
    await _setInt(key, time.millisecondsSinceEpoch);
  }

  // ---- 编辑草稿（设备本地，不参与 WebDAV 同步） ----

  Future<String?> getDraft(String key) async => _prefs.getString(key);

  Future<void> putDraft(String key, String value) async {
    await _prefs.setString(key, value);
  }

  Future<void> removeDraft(String key) async {
    await _prefs.remove(key);
  }
}

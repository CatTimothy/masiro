import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
    Locale.fromSubtags(
        languageCode: 'zh', countryCode: 'HK', scriptCode: 'Hant'),
    Locale.fromSubtags(
        languageCode: 'zh', countryCode: 'TW', scriptCode: 'Hant')
  ];

  /// No description provided for @home.
  ///
  /// In zh, this message translates to:
  /// **'首页'**
  String get home;

  /// No description provided for @otherImageCache.
  ///
  /// In zh, this message translates to:
  /// **'其他图片缓存'**
  String get otherImageCache;

  /// No description provided for @avatarCache.
  ///
  /// In zh, this message translates to:
  /// **'头像缓存'**
  String get avatarCache;

  /// No description provided for @keepAvatarCache.
  ///
  /// In zh, this message translates to:
  /// **'头像缓存不受自动清理影响'**
  String get keepAvatarCache;

  /// No description provided for @discover.
  ///
  /// In zh, this message translates to:
  /// **'发现'**
  String get discover;

  /// No description provided for @quickMenu.
  ///
  /// In zh, this message translates to:
  /// **'快捷菜单'**
  String get quickMenu;

  /// No description provided for @customize.
  ///
  /// In zh, this message translates to:
  /// **'自定义'**
  String get customize;

  /// No description provided for @quickMenuCustomize.
  ///
  /// In zh, this message translates to:
  /// **'自定义快捷菜单'**
  String get quickMenuCustomize;

  /// No description provided for @quickMenuEmpty.
  ///
  /// In zh, this message translates to:
  /// **'还没有选择快捷入口'**
  String get quickMenuEmpty;

  /// No description provided for @quickMenuPickerHint.
  ///
  /// In zh, this message translates to:
  /// **'选择要显示在「发现」页的入口'**
  String get quickMenuPickerHint;

  /// No description provided for @restoreDefault.
  ///
  /// In zh, this message translates to:
  /// **'恢复默认'**
  String get restoreDefault;

  /// No description provided for @favorites.
  ///
  /// In zh, this message translates to:
  /// **'收藏'**
  String get favorites;

  /// No description provided for @settings.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get settings;

  /// No description provided for @more.
  ///
  /// In zh, this message translates to:
  /// **'更多'**
  String get more;

  /// No description provided for @showWindow.
  ///
  /// In zh, this message translates to:
  /// **'显示窗口'**
  String get showWindow;

  /// No description provided for @hideWindow.
  ///
  /// In zh, this message translates to:
  /// **'隐藏窗口'**
  String get hideWindow;

  /// No description provided for @exit.
  ///
  /// In zh, this message translates to:
  /// **'退出'**
  String get exit;

  /// No description provided for @login.
  ///
  /// In zh, this message translates to:
  /// **'登录'**
  String get login;

  /// No description provided for @mobilePhoneLoginTip.
  ///
  /// In zh, this message translates to:
  /// **'请在网页中登录，登录成功后点击右上角按钮关闭当前页面'**
  String get mobilePhoneLoginTip;

  /// No description provided for @desktopLoginTip.
  ///
  /// In zh, this message translates to:
  /// **'点击下面按钮将打开本地安装的 Chrome 或 Chromium 浏览器，请手动输入帐号密码进行登录，本软件在检测到登录成功后会自动关闭浏览器'**
  String get desktopLoginTip;

  /// No description provided for @chromePath.
  ///
  /// In zh, this message translates to:
  /// **'Chrome 或 Chromium 安装位置:'**
  String get chromePath;

  /// No description provided for @chromeNotFound.
  ///
  /// In zh, this message translates to:
  /// **'未检测到 Chrome 或 Chromium 浏览器'**
  String get chromeNotFound;

  /// No description provided for @author.
  ///
  /// In zh, this message translates to:
  /// **'作者'**
  String get author;

  /// No description provided for @translator.
  ///
  /// In zh, this message translates to:
  /// **'翻译'**
  String get translator;

  /// No description provided for @status.
  ///
  /// In zh, this message translates to:
  /// **'状态'**
  String get status;

  /// No description provided for @originalBook.
  ///
  /// In zh, this message translates to:
  /// **'原创'**
  String get originalBook;

  /// No description provided for @lastUpdated.
  ///
  /// In zh, this message translates to:
  /// **'最近更新'**
  String get lastUpdated;

  /// No description provided for @brief.
  ///
  /// In zh, this message translates to:
  /// **'简介'**
  String get brief;

  /// No description provided for @errorTip.
  ///
  /// In zh, this message translates to:
  /// **'出错啦~'**
  String get errorTip;

  /// No description provided for @errorNetwork.
  ///
  /// In zh, this message translates to:
  /// **'网络连接失败，请检查网络后重试'**
  String get errorNetwork;

  /// No description provided for @errorTimeout.
  ///
  /// In zh, this message translates to:
  /// **'请求超时，请稍后重试'**
  String get errorTimeout;

  /// No description provided for @errorUnauthorized.
  ///
  /// In zh, this message translates to:
  /// **'登录状态已失效，请重新登录'**
  String get errorUnauthorized;

  /// No description provided for @errorForbidden.
  ///
  /// In zh, this message translates to:
  /// **'没有访问权限'**
  String get errorForbidden;

  /// No description provided for @errorCloudflareChallenge.
  ///
  /// In zh, this message translates to:
  /// **'站点要求安全验证，请完成验证后重试'**
  String get errorCloudflareChallenge;

  /// No description provided for @cloudflareVerifyTitle.
  ///
  /// In zh, this message translates to:
  /// **'安全验证'**
  String get cloudflareVerifyTitle;

  /// No description provided for @cloudflareVerifyHint.
  ///
  /// In zh, this message translates to:
  /// **'请完成下方的 Cloudflare 验证，通过后会自动返回'**
  String get cloudflareVerifyHint;

  /// No description provided for @cloudflareNoticeBody.
  ///
  /// In zh, this message translates to:
  /// **'站点要求安全验证，消息检查已暂停。请打开应用并完成验证'**
  String get cloudflareNoticeBody;

  /// No description provided for @errorNotFound.
  ///
  /// In zh, this message translates to:
  /// **'内容不存在或已被删除'**
  String get errorNotFound;

  /// No description provided for @errorServer.
  ///
  /// In zh, this message translates to:
  /// **'服务器出错了，请稍后重试'**
  String get errorServer;

  /// No description provided for @errorParse.
  ///
  /// In zh, this message translates to:
  /// **'页面解析失败，站点可能已改版'**
  String get errorParse;

  /// No description provided for @errorUnknown.
  ///
  /// In zh, this message translates to:
  /// **'发生未知错误，请稍后重试'**
  String get errorUnknown;

  /// No description provided for @previousPage.
  ///
  /// In zh, this message translates to:
  /// **'上一页'**
  String get previousPage;

  /// No description provided for @nextPage.
  ///
  /// In zh, this message translates to:
  /// **'下一页'**
  String get nextPage;

  /// No description provided for @menu.
  ///
  /// In zh, this message translates to:
  /// **'菜单'**
  String get menu;

  /// No description provided for @detail.
  ///
  /// In zh, this message translates to:
  /// **'详情'**
  String get detail;

  /// No description provided for @noContentMessage.
  ///
  /// In zh, this message translates to:
  /// **'- 空空如也 -'**
  String get noContentMessage;

  /// No description provided for @noMoreContentTip.
  ///
  /// In zh, this message translates to:
  /// **'没有更多啦~'**
  String get noMoreContentTip;

  /// No description provided for @levelLimitMessage.
  ///
  /// In zh, this message translates to:
  /// **'等级 {level} 以上用户才能访问'**
  String levelLimitMessage(Object level);

  /// No description provided for @levelLimitAndCostMessage.
  ///
  /// In zh, this message translates to:
  /// **'等级 {level} 以上用户才能访问，将消耗 {cost}G'**
  String levelLimitAndCostMessage(Object cost, Object level);

  /// No description provided for @easyRefreshDragText.
  ///
  /// In zh, this message translates to:
  /// **'下拉刷新'**
  String get easyRefreshDragText;

  /// No description provided for @easyRefreshArmedText.
  ///
  /// In zh, this message translates to:
  /// **'松开刷新'**
  String get easyRefreshArmedText;

  /// No description provided for @easyRefreshReadyText.
  ///
  /// In zh, this message translates to:
  /// **'刷新中...'**
  String get easyRefreshReadyText;

  /// No description provided for @easyRefreshProcessingText.
  ///
  /// In zh, this message translates to:
  /// **'刷新中...'**
  String get easyRefreshProcessingText;

  /// No description provided for @easyRefreshProcessedText.
  ///
  /// In zh, this message translates to:
  /// **'刷新成功'**
  String get easyRefreshProcessedText;

  /// No description provided for @easyRefreshNoMoreText.
  ///
  /// In zh, this message translates to:
  /// **'没有更多了'**
  String get easyRefreshNoMoreText;

  /// No description provided for @easyRefreshFailedText.
  ///
  /// In zh, this message translates to:
  /// **'刷新失败'**
  String get easyRefreshFailedText;

  /// No description provided for @easyRefreshMessageText.
  ///
  /// In zh, this message translates to:
  /// **'上次刷新时间: %T'**
  String get easyRefreshMessageText;

  /// No description provided for @easyRefreshFooterDragText.
  ///
  /// In zh, this message translates to:
  /// **'上拉加载更多'**
  String get easyRefreshFooterDragText;

  /// No description provided for @easyRefreshFooterArmedText.
  ///
  /// In zh, this message translates to:
  /// **'松开加载更多'**
  String get easyRefreshFooterArmedText;

  /// No description provided for @easyRefreshFooterReadyText.
  ///
  /// In zh, this message translates to:
  /// **'加载中...'**
  String get easyRefreshFooterReadyText;

  /// No description provided for @easyRefreshFooterProcessingText.
  ///
  /// In zh, this message translates to:
  /// **'加载中...'**
  String get easyRefreshFooterProcessingText;

  /// No description provided for @easyRefreshFooterProcessedText.
  ///
  /// In zh, this message translates to:
  /// **'加载成功'**
  String get easyRefreshFooterProcessedText;

  /// No description provided for @easyRefreshFooterNoMoreText.
  ///
  /// In zh, this message translates to:
  /// **'没有更多了'**
  String get easyRefreshFooterNoMoreText;

  /// No description provided for @easyRefreshFooterFailedText.
  ///
  /// In zh, this message translates to:
  /// **'加载失败'**
  String get easyRefreshFooterFailedText;

  /// No description provided for @easyRefreshFooterMessageText.
  ///
  /// In zh, this message translates to:
  /// **'上次加载时间: %T'**
  String get easyRefreshFooterMessageText;

  /// No description provided for @startReading.
  ///
  /// In zh, this message translates to:
  /// **'开始阅读'**
  String get startReading;

  /// No description provided for @costMessage.
  ///
  /// In zh, this message translates to:
  /// **'购买当前章节将消耗 {cost}G'**
  String costMessage(Object cost);

  /// No description provided for @pay.
  ///
  /// In zh, this message translates to:
  /// **'支付'**
  String get pay;

  /// No description provided for @isPaying.
  ///
  /// In zh, this message translates to:
  /// **'支付中...'**
  String get isPaying;

  /// No description provided for @coin.
  ///
  /// In zh, this message translates to:
  /// **'金币'**
  String get coin;

  /// No description provided for @fan.
  ///
  /// In zh, this message translates to:
  /// **'粉丝'**
  String get fan;

  /// No description provided for @id.
  ///
  /// In zh, this message translates to:
  /// **'ID'**
  String get id;

  /// No description provided for @signIn.
  ///
  /// In zh, this message translates to:
  /// **'签到'**
  String get signIn;

  /// No description provided for @hasSignedIn.
  ///
  /// In zh, this message translates to:
  /// **'今日已打卡'**
  String get hasSignedIn;

  /// No description provided for @license.
  ///
  /// In zh, this message translates to:
  /// **'开源协议'**
  String get license;

  /// No description provided for @close.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get close;

  /// No description provided for @cancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get cancel;

  /// No description provided for @confirm.
  ///
  /// In zh, this message translates to:
  /// **'确认'**
  String get confirm;

  /// No description provided for @themeMode.
  ///
  /// In zh, this message translates to:
  /// **'主题模式'**
  String get themeMode;

  /// No description provided for @lightMode.
  ///
  /// In zh, this message translates to:
  /// **'日间模式'**
  String get lightMode;

  /// No description provided for @dartMode.
  ///
  /// In zh, this message translates to:
  /// **'夜间模式'**
  String get dartMode;

  /// No description provided for @systemMode.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get systemMode;

  /// No description provided for @themeColor.
  ///
  /// In zh, this message translates to:
  /// **'主题颜色'**
  String get themeColor;

  /// No description provided for @primaryColor.
  ///
  /// In zh, this message translates to:
  /// **'主色调'**
  String get primaryColor;

  /// No description provided for @wheelColor.
  ///
  /// In zh, this message translates to:
  /// **'自定义'**
  String get wheelColor;

  /// No description provided for @reset.
  ///
  /// In zh, this message translates to:
  /// **'重置'**
  String get reset;

  /// No description provided for @collapse.
  ///
  /// In zh, this message translates to:
  /// **'折叠'**
  String get collapse;

  /// No description provided for @expand.
  ///
  /// In zh, this message translates to:
  /// **'展开'**
  String get expand;

  /// No description provided for @logout.
  ///
  /// In zh, this message translates to:
  /// **'登出'**
  String get logout;

  /// No description provided for @logoutPrompt.
  ///
  /// In zh, this message translates to:
  /// **'将清除本地存储的数据，包括但不限于登录信息和历史记录，确定要退出登录吗?'**
  String get logoutPrompt;

  /// No description provided for @about.
  ///
  /// In zh, this message translates to:
  /// **'关于'**
  String get about;

  /// No description provided for @currentVersion.
  ///
  /// In zh, this message translates to:
  /// **'当前版本'**
  String get currentVersion;

  /// No description provided for @projectHomepage.
  ///
  /// In zh, this message translates to:
  /// **'项目主页'**
  String get projectHomepage;

  /// No description provided for @websiteHomepage.
  ///
  /// In zh, this message translates to:
  /// **'网站主页'**
  String get websiteHomepage;

  /// No description provided for @copied.
  ///
  /// In zh, this message translates to:
  /// **'已复制'**
  String get copied;

  /// No description provided for @fontSize.
  ///
  /// In zh, this message translates to:
  /// **'文字大小'**
  String get fontSize;

  /// No description provided for @switchAccounts.
  ///
  /// In zh, this message translates to:
  /// **'切换账号'**
  String get switchAccounts;

  /// No description provided for @deleteAccount.
  ///
  /// In zh, this message translates to:
  /// **'删除账号'**
  String get deleteAccount;

  /// No description provided for @readerPaper.
  ///
  /// In zh, this message translates to:
  /// **'背景'**
  String get readerPaper;

  /// No description provided for @readerPaperTheme.
  ///
  /// In zh, this message translates to:
  /// **'跟随主题'**
  String get readerPaperTheme;

  /// No description provided for @readerPaperColor.
  ///
  /// In zh, this message translates to:
  /// **'纯色'**
  String get readerPaperColor;

  /// No description provided for @readerPaperBuiltin.
  ///
  /// In zh, this message translates to:
  /// **'内置背景'**
  String get readerPaperBuiltin;

  /// No description provided for @readerPaperImage.
  ///
  /// In zh, this message translates to:
  /// **'自定义图片'**
  String get readerPaperImage;

  /// No description provided for @readerPaperPickImage.
  ///
  /// In zh, this message translates to:
  /// **'选择图片'**
  String get readerPaperPickImage;

  /// No description provided for @readerPaperFitCrop.
  ///
  /// In zh, this message translates to:
  /// **'裁切铺满'**
  String get readerPaperFitCrop;

  /// No description provided for @readerPaperFitContain.
  ///
  /// In zh, this message translates to:
  /// **'完整显示'**
  String get readerPaperFitContain;

  /// No description provided for @readerPaperFitStretch.
  ///
  /// In zh, this message translates to:
  /// **'拉伸铺满'**
  String get readerPaperFitStretch;

  /// No description provided for @readerPaperLetterbox.
  ///
  /// In zh, this message translates to:
  /// **'留白颜色'**
  String get readerPaperLetterbox;

  /// No description provided for @readerPaperBlur.
  ///
  /// In zh, this message translates to:
  /// **'图片模糊'**
  String get readerPaperBlur;

  /// No description provided for @readerPaperGrayscale.
  ///
  /// In zh, this message translates to:
  /// **'黑白程度'**
  String get readerPaperGrayscale;

  /// No description provided for @readerPaperDark.
  ///
  /// In zh, this message translates to:
  /// **'深色背景'**
  String get readerPaperDark;

  /// No description provided for @readerPaperVineYellow.
  ///
  /// In zh, this message translates to:
  /// **'米黄羊皮纸'**
  String get readerPaperVineYellow;

  /// No description provided for @readerTextColorAuto.
  ///
  /// In zh, this message translates to:
  /// **'文字颜色跟随背景'**
  String get readerTextColorAuto;

  /// No description provided for @readerDirection.
  ///
  /// In zh, this message translates to:
  /// **'阅读方向'**
  String get readerDirection;

  /// No description provided for @readerDirectionVertical.
  ///
  /// In zh, this message translates to:
  /// **'上下滚动'**
  String get readerDirectionVertical;

  /// No description provided for @readerDirectionLtr.
  ///
  /// In zh, this message translates to:
  /// **'左右翻页（从左往右）'**
  String get readerDirectionLtr;

  /// No description provided for @readerDirectionRtl.
  ///
  /// In zh, this message translates to:
  /// **'左右翻页（从右往左）'**
  String get readerDirectionRtl;

  /// No description provided for @readerDirectionPerNovel.
  ///
  /// In zh, this message translates to:
  /// **'仅对本作品生效'**
  String get readerDirectionPerNovel;

  /// No description provided for @readerDirectionPerNovelHint.
  ///
  /// In zh, this message translates to:
  /// **'其它作品仍使用全局设置'**
  String get readerDirectionPerNovelHint;

  /// No description provided for @autoNextChapter.
  ///
  /// In zh, this message translates to:
  /// **'连续翻章'**
  String get autoNextChapter;

  /// No description provided for @autoNextChapterHint.
  ///
  /// In zh, this message translates to:
  /// **'读到章节末尾继续翻页时自动进入下一章'**
  String get autoNextChapterHint;

  /// No description provided for @noPreviousChapter.
  ///
  /// In zh, this message translates to:
  /// **'已经是第一章了'**
  String get noPreviousChapter;

  /// No description provided for @noNextChapter.
  ///
  /// In zh, this message translates to:
  /// **'已经是最后一章了'**
  String get noNextChapter;

  /// No description provided for @readerMarginHorizontal.
  ///
  /// In zh, this message translates to:
  /// **'左右留白'**
  String get readerMarginHorizontal;

  /// No description provided for @volumeKeysPageTurn.
  ///
  /// In zh, this message translates to:
  /// **'音量键翻页'**
  String get volumeKeysPageTurn;

  /// No description provided for @volumeKeysPageTurnHint.
  ///
  /// In zh, this message translates to:
  /// **'阅读时按音量键翻上一页/下一页'**
  String get volumeKeysPageTurnHint;

  /// No description provided for @readerShowOriginalBlank.
  ///
  /// In zh, this message translates to:
  /// **'显示原文空白'**
  String get readerShowOriginalBlank;

  /// No description provided for @readerShowOriginalBlankHint.
  ///
  /// In zh, this message translates to:
  /// **'按原文显示段落之间的空行（默认隐藏）'**
  String get readerShowOriginalBlankHint;

  /// No description provided for @readerFirstLineIndent.
  ///
  /// In zh, this message translates to:
  /// **'首行缩进'**
  String get readerFirstLineIndent;

  /// No description provided for @readerFirstLineIndentHint.
  ///
  /// In zh, this message translates to:
  /// **'段落首行缩进两字；原文已有空格的段落保持原样'**
  String get readerFirstLineIndentHint;

  /// No description provided for @readerSettings.
  ///
  /// In zh, this message translates to:
  /// **'阅读设置'**
  String get readerSettings;

  /// No description provided for @zhVariant.
  ///
  /// In zh, this message translates to:
  /// **'简繁转换'**
  String get zhVariant;

  /// No description provided for @zhVariantHint.
  ///
  /// In zh, this message translates to:
  /// **'只转换可阅读的内容（标题、正文、简介等），不影响界面文字'**
  String get zhVariantHint;

  /// No description provided for @zhVariantNone.
  ///
  /// In zh, this message translates to:
  /// **'不转换'**
  String get zhVariantNone;

  /// No description provided for @zhVariantSimplified.
  ///
  /// In zh, this message translates to:
  /// **'一律转换成简体'**
  String get zhVariantSimplified;

  /// No description provided for @zhVariantTraditional.
  ///
  /// In zh, this message translates to:
  /// **'一律转换成繁体'**
  String get zhVariantTraditional;

  /// No description provided for @novelBriefLinkInApp.
  ///
  /// In zh, this message translates to:
  /// **'链接用应用内打开'**
  String get novelBriefLinkInApp;

  /// No description provided for @novelBriefLinkInAppHint.
  ///
  /// In zh, this message translates to:
  /// **'关闭时简介和正文里的链接用系统浏览器打开'**
  String get novelBriefLinkInAppHint;

  /// No description provided for @settingsHideR17.
  ///
  /// In zh, this message translates to:
  /// **'屏蔽 R17 作品'**
  String get settingsHideR17;

  /// No description provided for @settingsHideR17Hint.
  ///
  /// In zh, this message translates to:
  /// **'列表里不显示带 R17 标签的作品'**
  String get settingsHideR17Hint;

  /// No description provided for @readerShowChapterActions.
  ///
  /// In zh, this message translates to:
  /// **'阅读页悬浮按钮'**
  String get readerShowChapterActions;

  /// No description provided for @readerShowChapterActionsHint.
  ///
  /// In zh, this message translates to:
  /// **'呼出底栏时在底栏上方显示点赞 / 分享 / 打赏按钮'**
  String get readerShowChapterActionsHint;

  /// No description provided for @readerAllowTextSelection.
  ///
  /// In zh, this message translates to:
  /// **'长按复制文字'**
  String get readerAllowTextSelection;

  /// No description provided for @readerAllowTextSelectionHint.
  ///
  /// In zh, this message translates to:
  /// **'长按正文可选择并复制'**
  String get readerAllowTextSelectionHint;

  /// No description provided for @readerLongPressImage.
  ///
  /// In zh, this message translates to:
  /// **'长按图片全屏查看'**
  String get readerLongPressImage;

  /// No description provided for @readerLongPressImageHint.
  ///
  /// In zh, this message translates to:
  /// **'关闭后单击图片即可全屏查看'**
  String get readerLongPressImageHint;

  /// No description provided for @readerMarginVertical.
  ///
  /// In zh, this message translates to:
  /// **'上下留白'**
  String get readerMarginVertical;

  /// No description provided for @addAnAccount.
  ///
  /// In zh, this message translates to:
  /// **'添加账号'**
  String get addAnAccount;

  /// No description provided for @novelComments.
  ///
  /// In zh, this message translates to:
  /// **'小说评论'**
  String get novelComments;

  /// No description provided for @chapterComments.
  ///
  /// In zh, this message translates to:
  /// **'章节评论'**
  String get chapterComments;

  /// No description provided for @reply.
  ///
  /// In zh, this message translates to:
  /// **'回复'**
  String get reply;

  /// No description provided for @viewMoreReplies.
  ///
  /// In zh, this message translates to:
  /// **'查看更多回复 ({count})'**
  String viewMoreReplies(Object count);

  /// No description provided for @jumpTo.
  ///
  /// In zh, this message translates to:
  /// **'跳转到'**
  String get jumpTo;

  /// No description provided for @theme.
  ///
  /// In zh, this message translates to:
  /// **'主题'**
  String get theme;

  /// No description provided for @logs.
  ///
  /// In zh, this message translates to:
  /// **'日志'**
  String get logs;

  /// No description provided for @copyLogs.
  ///
  /// In zh, this message translates to:
  /// **'复制日志'**
  String get copyLogs;

  /// No description provided for @clearLogs.
  ///
  /// In zh, this message translates to:
  /// **'清空日志'**
  String get clearLogs;

  /// No description provided for @logsCleared.
  ///
  /// In zh, this message translates to:
  /// **'日志已清空'**
  String get logsCleared;

  /// No description provided for @noLogs.
  ///
  /// In zh, this message translates to:
  /// **'暂无日志'**
  String get noLogs;

  /// No description provided for @logsCurrentRun.
  ///
  /// In zh, this message translates to:
  /// **'本次运行'**
  String get logsCurrentRun;

  /// No description provided for @logsHistory.
  ///
  /// In zh, this message translates to:
  /// **'历史日志'**
  String get logsHistory;

  /// No description provided for @logsSelectedCount.
  ///
  /// In zh, this message translates to:
  /// **'已选 {count} 项'**
  String logsSelectedCount(Object count);

  /// No description provided for @selectAllLogs.
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get selectAllLogs;

  /// No description provided for @deleteLogs.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get deleteLogs;

  /// No description provided for @deleteLogsConfirm.
  ///
  /// In zh, this message translates to:
  /// **'将删除选中的 {count} 天日志，确定吗？'**
  String deleteLogsConfirm(Object count);

  /// No description provided for @shareLogs.
  ///
  /// In zh, this message translates to:
  /// **'分享'**
  String get shareLogs;

  /// No description provided for @exportLogs.
  ///
  /// In zh, this message translates to:
  /// **'导出'**
  String get exportLogs;

  /// No description provided for @clearAllLogs.
  ///
  /// In zh, this message translates to:
  /// **'清空所有日志'**
  String get clearAllLogs;

  /// No description provided for @clearAllLogsConfirm.
  ///
  /// In zh, this message translates to:
  /// **'将删除历史日志和本次运行的日志，此操作不可恢复，确定吗？'**
  String get clearAllLogsConfirm;

  /// No description provided for @noHistoryLogs.
  ///
  /// In zh, this message translates to:
  /// **'暂无历史日志'**
  String get noHistoryLogs;

  /// No description provided for @logsDeleted.
  ///
  /// In zh, this message translates to:
  /// **'已删除选中的日志'**
  String get logsDeleted;

  /// No description provided for @logFileSubject.
  ///
  /// In zh, this message translates to:
  /// **'真白萌日志'**
  String get logFileSubject;

  /// No description provided for @logSaved.
  ///
  /// In zh, this message translates to:
  /// **'日志已保存'**
  String get logSaved;

  /// No description provided for @searchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索小说'**
  String get searchHint;

  /// No description provided for @initialPage.
  ///
  /// In zh, this message translates to:
  /// **'初始页面'**
  String get initialPage;

  /// No description provided for @initialPageHint.
  ///
  /// In zh, this message translates to:
  /// **'已保存，下次启动生效'**
  String get initialPageHint;

  /// No description provided for @hexColor.
  ///
  /// In zh, this message translates to:
  /// **'颜色代码'**
  String get hexColor;

  /// No description provided for @language.
  ///
  /// In zh, this message translates to:
  /// **'语言'**
  String get language;

  /// No description provided for @languageSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get languageSystem;

  /// No description provided for @languageZh.
  ///
  /// In zh, this message translates to:
  /// **'简体中文'**
  String get languageZh;

  /// No description provided for @languageZhHant.
  ///
  /// In zh, this message translates to:
  /// **'繁體中文'**
  String get languageZhHant;

  /// No description provided for @languageEn.
  ///
  /// In zh, this message translates to:
  /// **'English'**
  String get languageEn;

  /// No description provided for @filterOptions.
  ///
  /// In zh, this message translates to:
  /// **'筛选'**
  String get filterOptions;

  /// No description provided for @filterAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get filterAll;

  /// No description provided for @translatedWork.
  ///
  /// In zh, this message translates to:
  /// **'翻译'**
  String get translatedWork;

  /// No description provided for @sortBy.
  ///
  /// In zh, this message translates to:
  /// **'排序'**
  String get sortBy;

  /// No description provided for @tagFilter.
  ///
  /// In zh, this message translates to:
  /// **'标签'**
  String get tagFilter;

  /// No description provided for @dumpFilterForm.
  ///
  /// In zh, this message translates to:
  /// **'抓取筛选表单（调试）'**
  String get dumpFilterForm;

  /// No description provided for @dumpRecentUpdates.
  ///
  /// In zh, this message translates to:
  /// **'抓取最近更新（调试）'**
  String get dumpRecentUpdates;

  /// No description provided for @dumpFilterFormDone.
  ///
  /// In zh, this message translates to:
  /// **'已抓取 {count} 项，见日志'**
  String dumpFilterFormDone(Object count);

  /// No description provided for @dumpHomeSections.
  ///
  /// In zh, this message translates to:
  /// **'抓取首页板块（调试）'**
  String get dumpHomeSections;

  /// No description provided for @announcement.
  ///
  /// In zh, this message translates to:
  /// **'公告'**
  String get announcement;

  /// No description provided for @novelRecommendation.
  ///
  /// In zh, this message translates to:
  /// **'小说推荐'**
  String get novelRecommendation;

  /// No description provided for @searchHistory.
  ///
  /// In zh, this message translates to:
  /// **'搜索历史'**
  String get searchHistory;

  /// No description provided for @clearAll.
  ///
  /// In zh, this message translates to:
  /// **'全部清空'**
  String get clearAll;

  /// No description provided for @seeMore.
  ///
  /// In zh, this message translates to:
  /// **'查看更多'**
  String get seeMore;

  /// No description provided for @forumRecommendation.
  ///
  /// In zh, this message translates to:
  /// **'论坛推荐'**
  String get forumRecommendation;

  /// No description provided for @dumpCollectProbe.
  ///
  /// In zh, this message translates to:
  /// **'抓取收藏/随机接口（调试）'**
  String get dumpCollectProbe;

  /// No description provided for @dumpProbe.
  ///
  /// In zh, this message translates to:
  /// **'安全探测接口（调试）'**
  String get dumpProbe;

  /// No description provided for @randomRecommendation.
  ///
  /// In zh, this message translates to:
  /// **'随机推荐'**
  String get randomRecommendation;

  /// No description provided for @refresh.
  ///
  /// In zh, this message translates to:
  /// **'刷新'**
  String get refresh;

  /// No description provided for @dumpCollectForm.
  ///
  /// In zh, this message translates to:
  /// **'抓取收藏按钮结构（调试）'**
  String get dumpCollectForm;

  /// No description provided for @operationFailed.
  ///
  /// In zh, this message translates to:
  /// **'操作失败，请重试'**
  String get operationFailed;

  /// No description provided for @homeRefreshInterval.
  ///
  /// In zh, this message translates to:
  /// **'首页刷新频率'**
  String get homeRefreshInterval;

  /// No description provided for @never.
  ///
  /// In zh, this message translates to:
  /// **'不刷新'**
  String get never;

  /// No description provided for @immediately.
  ///
  /// In zh, this message translates to:
  /// **'立刻刷新'**
  String get immediately;

  /// No description provided for @everyMinutes.
  ///
  /// In zh, this message translates to:
  /// **'隔{minutes}分钟'**
  String everyMinutes(Object minutes);

  /// No description provided for @saved.
  ///
  /// In zh, this message translates to:
  /// **'已保存'**
  String get saved;

  /// No description provided for @refreshed.
  ///
  /// In zh, this message translates to:
  /// **'已刷新'**
  String get refreshed;

  /// No description provided for @rememberHomeTab.
  ///
  /// In zh, this message translates to:
  /// **'记住首页子页面'**
  String get rememberHomeTab;

  /// No description provided for @rememberHomeTabHint.
  ///
  /// In zh, this message translates to:
  /// **'切回首页时停留在上次的分页'**
  String get rememberHomeTabHint;

  /// No description provided for @continueReading.
  ///
  /// In zh, this message translates to:
  /// **'上次读到'**
  String get continueReading;

  /// No description provided for @autoSignInDone.
  ///
  /// In zh, this message translates to:
  /// **'已自动签到 {count} 个账号'**
  String autoSignInDone(Object count);

  /// No description provided for @alreadySignedIn.
  ///
  /// In zh, this message translates to:
  /// **'今日已打卡'**
  String get alreadySignedIn;

  /// No description provided for @signInNothingToDo.
  ///
  /// In zh, this message translates to:
  /// **'没有可签到的账号'**
  String get signInNothingToDo;

  /// No description provided for @history.
  ///
  /// In zh, this message translates to:
  /// **'历史记录'**
  String get history;

  /// No description provided for @clearHistory.
  ///
  /// In zh, this message translates to:
  /// **'清空历史'**
  String get clearHistory;

  /// No description provided for @autoSignIn.
  ///
  /// In zh, this message translates to:
  /// **'自动签到'**
  String get autoSignIn;

  /// No description provided for @autoSignInDescription.
  ///
  /// In zh, this message translates to:
  /// **'每天首次打开时替所有已登录账号签到'**
  String get autoSignInDescription;

  /// No description provided for @checkUpdate.
  ///
  /// In zh, this message translates to:
  /// **'检查版本更新'**
  String get checkUpdate;

  /// No description provided for @autoCheckUpdate.
  ///
  /// In zh, this message translates to:
  /// **'自动检查更新'**
  String get autoCheckUpdate;

  /// No description provided for @updateAvailable.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本'**
  String get updateAvailable;

  /// No description provided for @newVersion.
  ///
  /// In zh, this message translates to:
  /// **'新版本'**
  String get newVersion;

  /// No description provided for @download.
  ///
  /// In zh, this message translates to:
  /// **'下载'**
  String get download;

  /// No description provided for @chapterDownloaded.
  ///
  /// In zh, this message translates to:
  /// **'已下载'**
  String get chapterDownloaded;

  /// No description provided for @latestVersion.
  ///
  /// In zh, this message translates to:
  /// **'已是最新版本'**
  String get latestVersion;

  /// No description provided for @noReleaseYet.
  ///
  /// In zh, this message translates to:
  /// **'暂未发布版本'**
  String get noReleaseYet;

  /// No description provided for @reduceMotion.
  ///
  /// In zh, this message translates to:
  /// **'无动画模式'**
  String get reduceMotion;

  /// No description provided for @reduceMotionDescription.
  ///
  /// In zh, this message translates to:
  /// **'关闭页面转场、翻页与工具栏等动画，并把阅读方向改为左右翻页（从左往右）'**
  String get reduceMotionDescription;

  /// No description provided for @doubleBackToExit.
  ///
  /// In zh, this message translates to:
  /// **'连按两次返回退出'**
  String get doubleBackToExit;

  /// No description provided for @doubleBackToExitDescription.
  ///
  /// In zh, this message translates to:
  /// **'开启后需连续按两次返回键才退出 App'**
  String get doubleBackToExitDescription;

  /// No description provided for @pressAgainToExit.
  ///
  /// In zh, this message translates to:
  /// **'再按一次返回退出'**
  String get pressAgainToExit;

  /// No description provided for @restoreHomeTabOnLaunch.
  ///
  /// In zh, this message translates to:
  /// **'启动时恢复上次分页'**
  String get restoreHomeTabOnLaunch;

  /// No description provided for @restoreHomeTabOnLaunchHint.
  ///
  /// In zh, this message translates to:
  /// **'关闭时每次打开 App 都从「翻译」开始'**
  String get restoreHomeTabOnLaunchHint;

  /// No description provided for @backupTitle.
  ///
  /// In zh, this message translates to:
  /// **'备份与恢复'**
  String get backupTitle;

  /// No description provided for @backupExport.
  ///
  /// In zh, this message translates to:
  /// **'导出备份'**
  String get backupExport;

  /// No description provided for @backupExportHint.
  ///
  /// In zh, this message translates to:
  /// **'把所有账号、设置、阅读进度和自定义背景图导出成备份文件（.zip）'**
  String get backupExportHint;

  /// No description provided for @backupImport.
  ///
  /// In zh, this message translates to:
  /// **'导入备份'**
  String get backupImport;

  /// No description provided for @backupImportHint.
  ///
  /// In zh, this message translates to:
  /// **'选择备份文件（.zip）并输入密码恢复'**
  String get backupImportHint;

  /// No description provided for @backupShareAccount.
  ///
  /// In zh, this message translates to:
  /// **'分享当前账号'**
  String get backupShareAccount;

  /// No description provided for @backupShareAccountHint.
  ///
  /// In zh, this message translates to:
  /// **'只导出当前登录的账号（口令加密）'**
  String get backupShareAccountHint;

  /// No description provided for @backupPassword.
  ///
  /// In zh, this message translates to:
  /// **'设置密码'**
  String get backupPassword;

  /// No description provided for @backupPasswordHint.
  ///
  /// In zh, this message translates to:
  /// **'备份密码（至少 4 位）'**
  String get backupPasswordHint;

  /// No description provided for @backupContentHint.
  ///
  /// In zh, this message translates to:
  /// **'粘贴备份内容'**
  String get backupContentHint;

  /// No description provided for @backupActivated.
  ///
  /// In zh, this message translates to:
  /// **'备份已恢复，账号已就绪'**
  String get backupActivated;

  /// No description provided for @backupImported.
  ///
  /// In zh, this message translates to:
  /// **'已恢复 {count} 个账号'**
  String backupImported(Object count);

  /// No description provided for @backupNoAccount.
  ///
  /// In zh, this message translates to:
  /// **'当前没有登录的账号'**
  String get backupNoAccount;

  /// No description provided for @backupFailed.
  ///
  /// In zh, this message translates to:
  /// **'备份操作失败'**
  String get backupFailed;

  /// No description provided for @backupSaveFile.
  ///
  /// In zh, this message translates to:
  /// **'保存为文件'**
  String get backupSaveFile;

  /// No description provided for @backupPickFile.
  ///
  /// In zh, this message translates to:
  /// **'选择备份文件'**
  String get backupPickFile;

  /// No description provided for @backupSaved.
  ///
  /// In zh, this message translates to:
  /// **'备份已保存'**
  String get backupSaved;

  /// No description provided for @backupNotice.
  ///
  /// In zh, this message translates to:
  /// **'备份文件是压缩包，内含账号 cookie、阅读进度、自定义背景图和 WebDAV 配置，请妥善保管；导入后建议重启 App 让账号生效。'**
  String get backupNotice;

  /// No description provided for @probeCommentEditor.
  ///
  /// In zh, this message translates to:
  /// **'抓取评论编辑器（表情/@/图片）（调试）'**
  String get probeCommentEditor;

  /// No description provided for @comment.
  ///
  /// In zh, this message translates to:
  /// **'评论'**
  String get comment;

  /// No description provided for @commentBold.
  ///
  /// In zh, this message translates to:
  /// **'加粗'**
  String get commentBold;

  /// No description provided for @commentStrike.
  ///
  /// In zh, this message translates to:
  /// **'删除线'**
  String get commentStrike;

  /// No description provided for @commentQuote.
  ///
  /// In zh, this message translates to:
  /// **'引用'**
  String get commentQuote;

  /// No description provided for @commentLink.
  ///
  /// In zh, this message translates to:
  /// **'链接'**
  String get commentLink;

  /// No description provided for @commentLinkText.
  ///
  /// In zh, this message translates to:
  /// **'链接文字'**
  String get commentLinkText;

  /// No description provided for @commentLinkInsert.
  ///
  /// In zh, this message translates to:
  /// **'插入'**
  String get commentLinkInsert;

  /// No description provided for @commentEmoji.
  ///
  /// In zh, this message translates to:
  /// **'表情'**
  String get commentEmoji;

  /// No description provided for @commentMention.
  ///
  /// In zh, this message translates to:
  /// **'@用户'**
  String get commentMention;

  /// No description provided for @commentPreview.
  ///
  /// In zh, this message translates to:
  /// **'预览'**
  String get commentPreview;

  /// No description provided for @commentImage.
  ///
  /// In zh, this message translates to:
  /// **'图片'**
  String get commentImage;

  /// No description provided for @commentImageHint.
  ///
  /// In zh, this message translates to:
  /// **'图片链接'**
  String get commentImageHint;

  /// No description provided for @commentImageByUrl.
  ///
  /// In zh, this message translates to:
  /// **'网络图片（填链接）'**
  String get commentImageByUrl;

  /// No description provided for @commentImageUpload.
  ///
  /// In zh, this message translates to:
  /// **'上传图片'**
  String get commentImageUpload;

  /// No description provided for @commentImageUploadHint.
  ///
  /// In zh, this message translates to:
  /// **'每张图手续费 5G'**
  String get commentImageUploadHint;

  /// No description provided for @commentImageUploadFailed.
  ///
  /// In zh, this message translates to:
  /// **'图片上传失败'**
  String get commentImageUploadFailed;

  /// No description provided for @commentMentionHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索用户名'**
  String get commentMentionHint;

  /// No description provided for @commentMentionEmpty.
  ///
  /// In zh, this message translates to:
  /// **'没有找到用户'**
  String get commentMentionEmpty;

  /// No description provided for @commentDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除评论'**
  String get commentDelete;

  /// No description provided for @commentDeleted.
  ///
  /// In zh, this message translates to:
  /// **'已删除'**
  String get commentDeleted;

  /// No description provided for @commentDeleteFailed.
  ///
  /// In zh, this message translates to:
  /// **'删除失败，请稍后重试'**
  String get commentDeleteFailed;

  /// No description provided for @commentReport.
  ///
  /// In zh, this message translates to:
  /// **'举报'**
  String get commentReport;

  /// No description provided for @commentReportReason.
  ///
  /// In zh, this message translates to:
  /// **'举报理由'**
  String get commentReportReason;

  /// No description provided for @commentReportEmpty.
  ///
  /// In zh, this message translates to:
  /// **'举报理由不能为空'**
  String get commentReportEmpty;

  /// No description provided for @commentReported.
  ///
  /// In zh, this message translates to:
  /// **'举报成功'**
  String get commentReported;

  /// No description provided for @commentReportFailed.
  ///
  /// In zh, this message translates to:
  /// **'举报失败，请稍后重试'**
  String get commentReportFailed;

  /// No description provided for @send.
  ///
  /// In zh, this message translates to:
  /// **'发送'**
  String get send;

  /// No description provided for @commentInputHint.
  ///
  /// In zh, this message translates to:
  /// **'说点什么…'**
  String get commentInputHint;

  /// No description provided for @commentEmpty.
  ///
  /// In zh, this message translates to:
  /// **'评论内容不能为空'**
  String get commentEmpty;

  /// No description provided for @commentFailed.
  ///
  /// In zh, this message translates to:
  /// **'评论失败，请稍后重试'**
  String get commentFailed;

  /// No description provided for @commentPosted.
  ///
  /// In zh, this message translates to:
  /// **'评论成功'**
  String get commentPosted;

  /// No description provided for @reward.
  ///
  /// In zh, this message translates to:
  /// **'打赏'**
  String get reward;

  /// No description provided for @rewardTaxTitle.
  ///
  /// In zh, this message translates to:
  /// **'税率：'**
  String get rewardTaxTitle;

  /// No description provided for @rewardTaxPrincipal.
  ///
  /// In zh, this message translates to:
  /// **'本金 (G)'**
  String get rewardTaxPrincipal;

  /// No description provided for @rewardTaxAmount.
  ///
  /// In zh, this message translates to:
  /// **'税金 (G)'**
  String get rewardTaxAmount;

  /// No description provided for @rewardAmountHint.
  ///
  /// In zh, this message translates to:
  /// **'金额'**
  String get rewardAmountHint;

  /// No description provided for @rewardFailed.
  ///
  /// In zh, this message translates to:
  /// **'打赏失败，请检查登录状态或网络'**
  String get rewardFailed;

  /// No description provided for @authExpiredTitle.
  ///
  /// In zh, this message translates to:
  /// **'登录已过期'**
  String get authExpiredTitle;

  /// No description provided for @authExpiredHint.
  ///
  /// In zh, this message translates to:
  /// **'登录状态已失效，请重新登录后再继续使用。'**
  String get authExpiredHint;

  /// No description provided for @authExpiredRelogin.
  ///
  /// In zh, this message translates to:
  /// **'去登录'**
  String get authExpiredRelogin;

  /// No description provided for @cacheClean.
  ///
  /// In zh, this message translates to:
  /// **'缓存清理'**
  String get cacheClean;

  /// No description provided for @cacheCleared.
  ///
  /// In zh, this message translates to:
  /// **'缓存已清理'**
  String get cacheCleared;

  /// No description provided for @clear.
  ///
  /// In zh, this message translates to:
  /// **'清理'**
  String get clear;

  /// No description provided for @readerPageTurn.
  ///
  /// In zh, this message translates to:
  /// **'翻页动画'**
  String get readerPageTurn;

  /// No description provided for @readerPageTurnNone.
  ///
  /// In zh, this message translates to:
  /// **'默认'**
  String get readerPageTurnNone;

  /// No description provided for @readerPageTurnCover.
  ///
  /// In zh, this message translates to:
  /// **'覆盖'**
  String get readerPageTurnCover;

  /// No description provided for @readerPageTurnCurl.
  ///
  /// In zh, this message translates to:
  /// **'景深'**
  String get readerPageTurnCurl;

  /// No description provided for @readerPageTurnPeel.
  ///
  /// In zh, this message translates to:
  /// **'仿真'**
  String get readerPageTurnPeel;

  /// No description provided for @readerPageTurnTranslate.
  ///
  /// In zh, this message translates to:
  /// **'平移'**
  String get readerPageTurnTranslate;

  /// No description provided for @readerPageTurnCoverFade.
  ///
  /// In zh, this message translates to:
  /// **'覆盖（透明）'**
  String get readerPageTurnCoverFade;

  /// No description provided for @webDavSyncTitle.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 同步'**
  String get webDavSyncTitle;

  /// No description provided for @webDavSyncSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'通过 WebDAV 同步设置、阅读进度和账号数据'**
  String get webDavSyncSubtitle;

  /// No description provided for @webDavConfigTitle.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 配置'**
  String get webDavConfigTitle;

  /// No description provided for @webDavAddress.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 地址'**
  String get webDavAddress;

  /// No description provided for @webDavAddressHint.
  ///
  /// In zh, this message translates to:
  /// **'https://example.com/dav/'**
  String get webDavAddressHint;

  /// No description provided for @webDavUsername.
  ///
  /// In zh, this message translates to:
  /// **'用户名'**
  String get webDavUsername;

  /// No description provided for @webDavUsernameHint.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 用户名'**
  String get webDavUsernameHint;

  /// No description provided for @webDavPassword.
  ///
  /// In zh, this message translates to:
  /// **'密码'**
  String get webDavPassword;

  /// No description provided for @webDavPasswordHint.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 密码'**
  String get webDavPasswordHint;

  /// No description provided for @webDavSyncPassword.
  ///
  /// In zh, this message translates to:
  /// **'同步密码'**
  String get webDavSyncPassword;

  /// No description provided for @webDavSyncPasswordHint.
  ///
  /// In zh, this message translates to:
  /// **'首次设置后一直用于加密云端快照'**
  String get webDavSyncPasswordHint;

  /// No description provided for @webDavSyncPasswordWarning.
  ///
  /// In zh, this message translates to:
  /// **'同步密码不会上传到云端；修改后旧快照将无法解密。'**
  String get webDavSyncPasswordWarning;

  /// No description provided for @webDavTestConnection.
  ///
  /// In zh, this message translates to:
  /// **'测试连接'**
  String get webDavTestConnection;

  /// No description provided for @webDavTestSuccess.
  ///
  /// In zh, this message translates to:
  /// **'连接成功'**
  String get webDavTestSuccess;

  /// No description provided for @webDavTestFailed.
  ///
  /// In zh, this message translates to:
  /// **'连接失败'**
  String get webDavTestFailed;

  /// No description provided for @webDavSave.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get webDavSave;

  /// No description provided for @webDavMoreSettings.
  ///
  /// In zh, this message translates to:
  /// **'更多同步设置'**
  String get webDavMoreSettings;

  /// No description provided for @webDavConfigSaved.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 配置已保存'**
  String get webDavConfigSaved;

  /// No description provided for @webDavInvalidConfig.
  ///
  /// In zh, this message translates to:
  /// **'请填写 WebDAV 地址和同步密码'**
  String get webDavInvalidConfig;

  /// No description provided for @webDavConnection.
  ///
  /// In zh, this message translates to:
  /// **'连接'**
  String get webDavConnection;

  /// No description provided for @webDavMode.
  ///
  /// In zh, this message translates to:
  /// **'同步模式'**
  String get webDavMode;

  /// No description provided for @webDavModeRealtime.
  ///
  /// In zh, this message translates to:
  /// **'实时'**
  String get webDavModeRealtime;

  /// No description provided for @webDavModeDataSaver.
  ///
  /// In zh, this message translates to:
  /// **'省流'**
  String get webDavModeDataSaver;

  /// No description provided for @webDavModeManual.
  ///
  /// In zh, this message translates to:
  /// **'仅手动'**
  String get webDavModeManual;

  /// No description provided for @webDavModeRealtimeHint.
  ///
  /// In zh, this message translates to:
  /// **'修改后约 15 秒上传，最长 30 秒结算'**
  String get webDavModeRealtimeHint;

  /// No description provided for @webDavModeDataSaverHint.
  ///
  /// In zh, this message translates to:
  /// **'修改后最多合并 30 分钟再上传'**
  String get webDavModeDataSaverHint;

  /// No description provided for @webDavModeManualHint.
  ///
  /// In zh, this message translates to:
  /// **'只有点击同步才会执行'**
  String get webDavModeManualHint;

  /// No description provided for @webDavRetention.
  ///
  /// In zh, this message translates to:
  /// **'备份保留'**
  String get webDavRetention;

  /// No description provided for @webDavRetentionAll.
  ///
  /// In zh, this message translates to:
  /// **'所有平台'**
  String get webDavRetentionAll;

  /// No description provided for @webDavRetentionPerPlatform.
  ///
  /// In zh, this message translates to:
  /// **'每个平台'**
  String get webDavRetentionPerPlatform;

  /// No description provided for @webDavRetentionHint.
  ///
  /// In zh, this message translates to:
  /// **'每个平台各自保留的数量'**
  String get webDavRetentionHint;

  /// No description provided for @webDavScope.
  ///
  /// In zh, this message translates to:
  /// **'同步范围'**
  String get webDavScope;

  /// No description provided for @webDavScopeHint.
  ///
  /// In zh, this message translates to:
  /// **'取消勾选的数据不会上传，也不会被云端覆盖'**
  String get webDavScopeHint;

  /// No description provided for @webDavScopeAppSettings.
  ///
  /// In zh, this message translates to:
  /// **'应用设置'**
  String get webDavScopeAppSettings;

  /// No description provided for @webDavScopeReaderSettings.
  ///
  /// In zh, this message translates to:
  /// **'阅读设置'**
  String get webDavScopeReaderSettings;

  /// No description provided for @webDavScopeProgress.
  ///
  /// In zh, this message translates to:
  /// **'阅读进度'**
  String get webDavScopeProgress;

  /// No description provided for @webDavScopeReadingHistory.
  ///
  /// In zh, this message translates to:
  /// **'阅读历史'**
  String get webDavScopeReadingHistory;

  /// No description provided for @webDavScopeSearchHistory.
  ///
  /// In zh, this message translates to:
  /// **'搜索历史'**
  String get webDavScopeSearchHistory;

  /// No description provided for @webDavScopeAccounts.
  ///
  /// In zh, this message translates to:
  /// **'账号与 Cookie'**
  String get webDavScopeAccounts;

  /// No description provided for @webDavScopeFonts.
  ///
  /// In zh, this message translates to:
  /// **'自定义字体'**
  String get webDavScopeFonts;

  /// No description provided for @webDavScopePaper.
  ///
  /// In zh, this message translates to:
  /// **'自定义背景图片'**
  String get webDavScopePaper;

  /// No description provided for @webDavLogs.
  ///
  /// In zh, this message translates to:
  /// **'同步日志'**
  String get webDavLogs;

  /// No description provided for @webDavTasks.
  ///
  /// In zh, this message translates to:
  /// **'同步任务'**
  String get webDavTasks;

  /// No description provided for @webDavForceUpload.
  ///
  /// In zh, this message translates to:
  /// **'强制上传本机'**
  String get webDavForceUpload;

  /// No description provided for @webDavForceUploadTitle.
  ///
  /// In zh, this message translates to:
  /// **'强制上传本机？'**
  String get webDavForceUploadTitle;

  /// No description provided for @webDavForceUploadConfirm.
  ///
  /// In zh, this message translates to:
  /// **'将把本机数据作为最新备份上传，并覆盖云端较新的版本。'**
  String get webDavForceUploadConfirm;

  /// No description provided for @webDavRestore.
  ///
  /// In zh, this message translates to:
  /// **'从云端恢复'**
  String get webDavRestore;

  /// No description provided for @webDavRestoreTitle.
  ///
  /// In zh, this message translates to:
  /// **'选择云端备份'**
  String get webDavRestoreTitle;

  /// No description provided for @webDavRestoreConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'恢复云端备份？'**
  String get webDavRestoreConfirmTitle;

  /// No description provided for @webDavRestoreConfirm.
  ///
  /// In zh, this message translates to:
  /// **'将使用 {platform} 平台版本 {version} 的快照覆盖本机数据。'**
  String webDavRestoreConfirm(Object platform, Object version);

  /// No description provided for @webDavRestoreEmpty.
  ///
  /// In zh, this message translates to:
  /// **'云端没有可用备份'**
  String get webDavRestoreEmpty;

  /// No description provided for @webDavSyncNow.
  ///
  /// In zh, this message translates to:
  /// **'立即同步'**
  String get webDavSyncNow;

  /// No description provided for @webDavPending.
  ///
  /// In zh, this message translates to:
  /// **'待同步'**
  String get webDavPending;

  /// No description provided for @webDavSynced.
  ///
  /// In zh, this message translates to:
  /// **'已同步'**
  String get webDavSynced;

  /// No description provided for @webDavSyncing.
  ///
  /// In zh, this message translates to:
  /// **'同步中'**
  String get webDavSyncing;

  /// No description provided for @webDavSyncFailedShort.
  ///
  /// In zh, this message translates to:
  /// **'同步失败'**
  String get webDavSyncFailedShort;

  /// No description provided for @webDavNotConfigured.
  ///
  /// In zh, this message translates to:
  /// **'未配置'**
  String get webDavNotConfigured;

  /// No description provided for @webDavSyncErrorTitle.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 同步失败'**
  String get webDavSyncErrorTitle;

  /// No description provided for @webDavRetry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get webDavRetry;

  /// No description provided for @webDavViewTasks.
  ///
  /// In zh, this message translates to:
  /// **'查看任务'**
  String get webDavViewTasks;

  /// No description provided for @webDavLastSync.
  ///
  /// In zh, this message translates to:
  /// **'上次同步'**
  String get webDavLastSync;

  /// No description provided for @webDavNeverSynced.
  ///
  /// In zh, this message translates to:
  /// **'尚未同步'**
  String get webDavNeverSynced;

  /// No description provided for @webDavAdvancedSection.
  ///
  /// In zh, this message translates to:
  /// **'同步设置'**
  String get webDavAdvancedSection;

  /// No description provided for @syncTaskTitle.
  ///
  /// In zh, this message translates to:
  /// **'同步任务'**
  String get syncTaskTitle;

  /// No description provided for @syncTaskCurrent.
  ///
  /// In zh, this message translates to:
  /// **'当前任务'**
  String get syncTaskCurrent;

  /// No description provided for @syncTaskHistory.
  ///
  /// In zh, this message translates to:
  /// **'最近任务'**
  String get syncTaskHistory;

  /// No description provided for @syncTaskEmpty.
  ///
  /// In zh, this message translates to:
  /// **'暂无同步任务'**
  String get syncTaskEmpty;

  /// No description provided for @syncLogTitle.
  ///
  /// In zh, this message translates to:
  /// **'同步日志'**
  String get syncLogTitle;

  /// No description provided for @syncLogEmpty.
  ///
  /// In zh, this message translates to:
  /// **'暂无同步日志'**
  String get syncLogEmpty;

  /// No description provided for @syncLogClear.
  ///
  /// In zh, this message translates to:
  /// **'清空日志'**
  String get syncLogClear;

  /// No description provided for @syncLogClearConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'清空同步日志？'**
  String get syncLogClearConfirmTitle;

  /// No description provided for @syncLogClearConfirm.
  ///
  /// In zh, this message translates to:
  /// **'将清空本机保存的全部同步日志。'**
  String get syncLogClearConfirm;

  /// No description provided for @syncLogSuccess.
  ///
  /// In zh, this message translates to:
  /// **'成功'**
  String get syncLogSuccess;

  /// No description provided for @syncLogFailed.
  ///
  /// In zh, this message translates to:
  /// **'失败'**
  String get syncLogFailed;

  /// No description provided for @syncLogFile.
  ///
  /// In zh, this message translates to:
  /// **'文件'**
  String get syncLogFile;

  /// No description provided for @syncLogVersion.
  ///
  /// In zh, this message translates to:
  /// **'版本'**
  String get syncLogVersion;

  /// No description provided for @syncLogPlatform.
  ///
  /// In zh, this message translates to:
  /// **'平台'**
  String get syncLogPlatform;

  /// No description provided for @syncLogDuration.
  ///
  /// In zh, this message translates to:
  /// **'耗时'**
  String get syncLogDuration;

  /// No description provided for @syncLogError.
  ///
  /// In zh, this message translates to:
  /// **'错误'**
  String get syncLogError;

  /// No description provided for @syncTaskStatusRunning.
  ///
  /// In zh, this message translates to:
  /// **'进行中'**
  String get syncTaskStatusRunning;

  /// No description provided for @syncTaskStatusCompleted.
  ///
  /// In zh, this message translates to:
  /// **'已完成'**
  String get syncTaskStatusCompleted;

  /// No description provided for @syncTaskStatusFailed.
  ///
  /// In zh, this message translates to:
  /// **'失败'**
  String get syncTaskStatusFailed;

  /// No description provided for @syncTaskStatusCanceled.
  ///
  /// In zh, this message translates to:
  /// **'已取消'**
  String get syncTaskStatusCanceled;

  /// No description provided for @syncTaskActionSync.
  ///
  /// In zh, this message translates to:
  /// **'同步'**
  String get syncTaskActionSync;

  /// No description provided for @syncTaskActionUpload.
  ///
  /// In zh, this message translates to:
  /// **'上传'**
  String get syncTaskActionUpload;

  /// No description provided for @syncTaskActionDownload.
  ///
  /// In zh, this message translates to:
  /// **'下载'**
  String get syncTaskActionDownload;

  /// No description provided for @syncTaskActionForceUpload.
  ///
  /// In zh, this message translates to:
  /// **'强制上传'**
  String get syncTaskActionForceUpload;

  /// No description provided for @syncTaskActionRestore.
  ///
  /// In zh, this message translates to:
  /// **'恢复备份'**
  String get syncTaskActionRestore;

  /// No description provided for @syncTaskTriggerManual.
  ///
  /// In zh, this message translates to:
  /// **'手动'**
  String get syncTaskTriggerManual;

  /// No description provided for @syncTaskTriggerStartup.
  ///
  /// In zh, this message translates to:
  /// **'启动'**
  String get syncTaskTriggerStartup;

  /// No description provided for @syncTaskTriggerResume.
  ///
  /// In zh, this message translates to:
  /// **'回到前台'**
  String get syncTaskTriggerResume;

  /// No description provided for @syncTaskTriggerPause.
  ///
  /// In zh, this message translates to:
  /// **'切到后台'**
  String get syncTaskTriggerPause;

  /// No description provided for @syncTaskTriggerChange.
  ///
  /// In zh, this message translates to:
  /// **'数据变更'**
  String get syncTaskTriggerChange;

  /// No description provided for @syncTaskTriggerImport.
  ///
  /// In zh, this message translates to:
  /// **'导入备份'**
  String get syncTaskTriggerImport;

  /// No description provided for @syncTaskTriggerForce.
  ///
  /// In zh, this message translates to:
  /// **'强制上传'**
  String get syncTaskTriggerForce;

  /// No description provided for @syncTaskTriggerRestore.
  ///
  /// In zh, this message translates to:
  /// **'恢复备份'**
  String get syncTaskTriggerRestore;

  /// No description provided for @syncTaskTriggerRecovery.
  ///
  /// In zh, this message translates to:
  /// **'恢复上传状态'**
  String get syncTaskTriggerRecovery;

  /// No description provided for @syncLogDirectionUpload.
  ///
  /// In zh, this message translates to:
  /// **'上传'**
  String get syncLogDirectionUpload;

  /// No description provided for @syncLogDirectionDownload.
  ///
  /// In zh, this message translates to:
  /// **'下载'**
  String get syncLogDirectionDownload;

  /// No description provided for @syncLogDirectionCheck.
  ///
  /// In zh, this message translates to:
  /// **'检查'**
  String get syncLogDirectionCheck;

  /// No description provided for @syncLogDirectionDelete.
  ///
  /// In zh, this message translates to:
  /// **'清理'**
  String get syncLogDirectionDelete;

  /// No description provided for @syncPlatformUnknown.
  ///
  /// In zh, this message translates to:
  /// **'未知平台'**
  String get syncPlatformUnknown;

  /// No description provided for @syncErrorNotConfigured.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 尚未配置完成'**
  String get syncErrorNotConfigured;

  /// No description provided for @syncErrorAuth.
  ///
  /// In zh, this message translates to:
  /// **'认证失败，请检查 WebDAV 用户名或密码'**
  String get syncErrorAuth;

  /// No description provided for @syncErrorForbidden.
  ///
  /// In zh, this message translates to:
  /// **'服务器拒绝访问，请检查 WebDAV 权限'**
  String get syncErrorForbidden;

  /// No description provided for @syncErrorNotFound.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 地址或目录不存在'**
  String get syncErrorNotFound;

  /// No description provided for @syncErrorConflict.
  ///
  /// In zh, this message translates to:
  /// **'远端文件状态冲突'**
  String get syncErrorConflict;

  /// No description provided for @syncErrorMethodNotAllowed.
  ///
  /// In zh, this message translates to:
  /// **'这个 WebDAV 服务不支持同步所需的方法'**
  String get syncErrorMethodNotAllowed;

  /// No description provided for @syncErrorInsufficientStorage.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 空间不足'**
  String get syncErrorInsufficientStorage;

  /// No description provided for @syncErrorTimeout.
  ///
  /// In zh, this message translates to:
  /// **'连接超时，请稍后重试'**
  String get syncErrorTimeout;

  /// No description provided for @syncErrorNetwork.
  ///
  /// In zh, this message translates to:
  /// **'网络连接失败'**
  String get syncErrorNetwork;

  /// No description provided for @syncErrorProtocol.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 返回了无法识别的响应'**
  String get syncErrorProtocol;

  /// No description provided for @syncErrorServer.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 服务器错误'**
  String get syncErrorServer;

  /// No description provided for @syncErrorPassword.
  ///
  /// In zh, this message translates to:
  /// **'同步密码错误或云端快照无法解密'**
  String get syncErrorPassword;

  /// No description provided for @syncErrorFormat.
  ///
  /// In zh, this message translates to:
  /// **'云端快照格式不受支持或已损坏'**
  String get syncErrorFormat;

  /// No description provided for @syncErrorUnknown.
  ///
  /// In zh, this message translates to:
  /// **'发生未知错误'**
  String get syncErrorUnknown;

  /// No description provided for @syncLogActionPrune.
  ///
  /// In zh, this message translates to:
  /// **'清理旧备份'**
  String get syncLogActionPrune;

  /// No description provided for @syncPhasePreparing.
  ///
  /// In zh, this message translates to:
  /// **'准备中'**
  String get syncPhasePreparing;

  /// No description provided for @syncPhaseChecking.
  ///
  /// In zh, this message translates to:
  /// **'检查远端'**
  String get syncPhaseChecking;

  /// No description provided for @syncPhaseBuilding.
  ///
  /// In zh, this message translates to:
  /// **'生成快照'**
  String get syncPhaseBuilding;

  /// No description provided for @syncPhaseUploading.
  ///
  /// In zh, this message translates to:
  /// **'上传快照'**
  String get syncPhaseUploading;

  /// No description provided for @syncPhasePruning.
  ///
  /// In zh, this message translates to:
  /// **'清理旧备份'**
  String get syncPhasePruning;

  /// No description provided for @syncPhaseCompleted.
  ///
  /// In zh, this message translates to:
  /// **'已完成'**
  String get syncPhaseCompleted;

  /// No description provided for @syncPhaseUpToDate.
  ///
  /// In zh, this message translates to:
  /// **'已是最新'**
  String get syncPhaseUpToDate;

  /// No description provided for @syncPhaseDownloading.
  ///
  /// In zh, this message translates to:
  /// **'下载快照'**
  String get syncPhaseDownloading;

  /// No description provided for @syncPhaseApplying.
  ///
  /// In zh, this message translates to:
  /// **'应用快照'**
  String get syncPhaseApplying;

  /// No description provided for @syncPhaseFailed.
  ///
  /// In zh, this message translates to:
  /// **'失败'**
  String get syncPhaseFailed;

  /// No description provided for @syncLogPrivacyNote.
  ///
  /// In zh, this message translates to:
  /// **'日志不记录 WebDAV 地址、账号、密码、同步密码、Cookie 或账号列表；失败只记录错误类别。'**
  String get syncLogPrivacyNote;

  /// No description provided for @syncLogActionConfig.
  ///
  /// In zh, this message translates to:
  /// **'连接配置'**
  String get syncLogActionConfig;

  /// No description provided for @syncTaskTriggerConfig.
  ///
  /// In zh, this message translates to:
  /// **'配置'**
  String get syncTaskTriggerConfig;

  /// No description provided for @syncLogRemoteCount.
  ///
  /// In zh, this message translates to:
  /// **'远端快照 {count} 个'**
  String syncLogRemoteCount(Object count);

  /// No description provided for @syncLogCount.
  ///
  /// In zh, this message translates to:
  /// **'数量 {count} 项'**
  String syncLogCount(Object count);

  /// No description provided for @syncLogVersionPair.
  ///
  /// In zh, this message translates to:
  /// **'本机 v{local} · 远端 v{remote}'**
  String syncLogVersionPair(Object local, Object remote);

  /// No description provided for @syncLogBytes.
  ///
  /// In zh, this message translates to:
  /// **'大小（字节）'**
  String get syncLogBytes;

  /// No description provided for @syncLogStateStarted.
  ///
  /// In zh, this message translates to:
  /// **'开始同步'**
  String get syncLogStateStarted;

  /// No description provided for @syncLogStateScheduled.
  ///
  /// In zh, this message translates to:
  /// **'已安排自动同步'**
  String get syncLogStateScheduled;

  /// No description provided for @syncLogStateRecovered.
  ///
  /// In zh, this message translates to:
  /// **'已确认上次上传'**
  String get syncLogStateRecovered;

  /// No description provided for @syncLogStateRemoteListed.
  ///
  /// In zh, this message translates to:
  /// **'已读取远端快照'**
  String get syncLogStateRemoteListed;

  /// No description provided for @syncLogStateRemoteEmpty.
  ///
  /// In zh, this message translates to:
  /// **'云端没有快照'**
  String get syncLogStateRemoteEmpty;

  /// No description provided for @syncLogStateDownloaded.
  ///
  /// In zh, this message translates to:
  /// **'快照下载完成'**
  String get syncLogStateDownloaded;

  /// No description provided for @syncLogStateApplied.
  ///
  /// In zh, this message translates to:
  /// **'快照应用完成'**
  String get syncLogStateApplied;

  /// No description provided for @syncLogStateSnapshotBuilt.
  ///
  /// In zh, this message translates to:
  /// **'快照生成完成'**
  String get syncLogStateSnapshotBuilt;

  /// No description provided for @syncLogStateUploaded.
  ///
  /// In zh, this message translates to:
  /// **'快照上传完成'**
  String get syncLogStateUploaded;

  /// No description provided for @syncLogStateLatestUploading.
  ///
  /// In zh, this message translates to:
  /// **'开始更新 latest'**
  String get syncLogStateLatestUploading;

  /// No description provided for @syncLogStateLatestUploaded.
  ///
  /// In zh, this message translates to:
  /// **'latest 更新完成'**
  String get syncLogStateLatestUploaded;

  /// No description provided for @syncLogStateLatestUploadFailed.
  ///
  /// In zh, this message translates to:
  /// **'latest 更新失败'**
  String get syncLogStateLatestUploadFailed;

  /// No description provided for @syncLogStatePruned.
  ///
  /// In zh, this message translates to:
  /// **'旧备份清理完成'**
  String get syncLogStatePruned;

  /// No description provided for @syncLogStatePruneFailed.
  ///
  /// In zh, this message translates to:
  /// **'清理旧备份失败'**
  String get syncLogStatePruneFailed;

  /// No description provided for @syncLogStateTested.
  ///
  /// In zh, this message translates to:
  /// **'连接测试'**
  String get syncLogStateTested;

  /// No description provided for @syncLogStateResult.
  ///
  /// In zh, this message translates to:
  /// **'同步记录'**
  String get syncLogStateResult;

  /// No description provided for @historyOpenRecords.
  ///
  /// In zh, this message translates to:
  /// **'打开记录'**
  String get historyOpenRecords;

  /// No description provided for @historyReadingRecords.
  ///
  /// In zh, this message translates to:
  /// **'阅读记录'**
  String get historyReadingRecords;

  /// No description provided for @historyKindNovel.
  ///
  /// In zh, this message translates to:
  /// **'小说'**
  String get historyKindNovel;

  /// No description provided for @historyKindPost.
  ///
  /// In zh, this message translates to:
  /// **'帖子'**
  String get historyKindPost;

  /// No description provided for @historyKindWeb.
  ///
  /// In zh, this message translates to:
  /// **'网页'**
  String get historyKindWeb;

  /// No description provided for @historyNoOpenRecords.
  ///
  /// In zh, this message translates to:
  /// **'还没有打开记录'**
  String get historyNoOpenRecords;

  /// No description provided for @historyNoReadingRecords.
  ///
  /// In zh, this message translates to:
  /// **'还没有阅读记录'**
  String get historyNoReadingRecords;

  /// No description provided for @historyPageOf.
  ///
  /// In zh, this message translates to:
  /// **'第 {page}/{total} 页'**
  String historyPageOf(Object page, Object total);

  /// No description provided for @historyScrollProgress.
  ///
  /// In zh, this message translates to:
  /// **'滚动 {percent}%'**
  String historyScrollProgress(Object percent);

  /// No description provided for @historyUntitledNovel.
  ///
  /// In zh, this message translates to:
  /// **'小说 {id}'**
  String historyUntitledNovel(Object id);

  /// No description provided for @noticePushSettings.
  ///
  /// In zh, this message translates to:
  /// **'消息推送'**
  String get noticePushSettings;

  /// No description provided for @noticePushEnable.
  ///
  /// In zh, this message translates to:
  /// **'启用消息推送'**
  String get noticePushEnable;

  /// No description provided for @noticePushEnableHint.
  ///
  /// In zh, this message translates to:
  /// **'后台检查小说更新、系统消息和回复'**
  String get noticePushEnableHint;

  /// No description provided for @noticePushAllAccounts.
  ///
  /// In zh, this message translates to:
  /// **'推送所有账号'**
  String get noticePushAllAccounts;

  /// No description provided for @noticePushAllAccountsHint.
  ///
  /// In zh, this message translates to:
  /// **'每个账号单独检查；通知标题会显示账号名'**
  String get noticePushAllAccountsHint;

  /// No description provided for @noticePushTypes.
  ///
  /// In zh, this message translates to:
  /// **'推送类型'**
  String get noticePushTypes;

  /// No description provided for @noticePushNovelUpdate.
  ///
  /// In zh, this message translates to:
  /// **'小说更新'**
  String get noticePushNovelUpdate;

  /// No description provided for @noticePushSystem.
  ///
  /// In zh, this message translates to:
  /// **'系统消息'**
  String get noticePushSystem;

  /// No description provided for @noticePushReply.
  ///
  /// In zh, this message translates to:
  /// **'回复'**
  String get noticePushReply;

  /// No description provided for @noticePushInterval.
  ///
  /// In zh, this message translates to:
  /// **'检查间隔'**
  String get noticePushInterval;

  /// No description provided for @noticePushHideContent.
  ///
  /// In zh, this message translates to:
  /// **'隐藏通知正文'**
  String get noticePushHideContent;

  /// No description provided for @noticePushHideContentHint.
  ///
  /// In zh, this message translates to:
  /// **'只显示消息类型和数量'**
  String get noticePushHideContentHint;

  /// No description provided for @noticePushBackground.
  ///
  /// In zh, this message translates to:
  /// **'后台保活'**
  String get noticePushBackground;

  /// No description provided for @noticePushBackgroundHint.
  ///
  /// In zh, this message translates to:
  /// **'保持后台检查；系统允许时重启后自动恢复。'**
  String get noticePushBackgroundHint;

  /// No description provided for @noticePushBackgroundUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'当前平台不支持后台保活'**
  String get noticePushBackgroundUnsupported;

  /// No description provided for @noticePushBatteryOptimization.
  ///
  /// In zh, this message translates to:
  /// **'忽略电池优化'**
  String get noticePushBatteryOptimization;

  /// No description provided for @noticePushBatteryOptimizationOn.
  ///
  /// In zh, this message translates to:
  /// **'已允许后台运行'**
  String get noticePushBatteryOptimizationOn;

  /// No description provided for @noticePushBatteryOptimizationOff.
  ///
  /// In zh, this message translates to:
  /// **'未允许；切到其它 App 可能被系统暂停'**
  String get noticePushBatteryOptimizationOff;

  /// No description provided for @noticePushAllow.
  ///
  /// In zh, this message translates to:
  /// **'允许'**
  String get noticePushAllow;

  /// No description provided for @noticePushNotificationPermission.
  ///
  /// In zh, this message translates to:
  /// **'通知权限'**
  String get noticePushNotificationPermission;

  /// No description provided for @noticePushNotificationPermissionOn.
  ///
  /// In zh, this message translates to:
  /// **'已授权'**
  String get noticePushNotificationPermissionOn;

  /// No description provided for @noticePushNotificationPermissionOff.
  ///
  /// In zh, this message translates to:
  /// **'未授权'**
  String get noticePushNotificationPermissionOff;

  /// No description provided for @noticePushNotificationGrant.
  ///
  /// In zh, this message translates to:
  /// **'授权'**
  String get noticePushNotificationGrant;

  /// No description provided for @noticePushBackgroundTitle.
  ///
  /// In zh, this message translates to:
  /// **'真白萌消息'**
  String get noticePushBackgroundTitle;

  /// No description provided for @noticePushBackgroundText.
  ///
  /// In zh, this message translates to:
  /// **'正在检查小说更新、系统消息和回复'**
  String get noticePushBackgroundText;

  /// No description provided for @noticePushChannelNovel.
  ///
  /// In zh, this message translates to:
  /// **'小说更新'**
  String get noticePushChannelNovel;

  /// No description provided for @noticePushChannelSystem.
  ///
  /// In zh, this message translates to:
  /// **'系统消息'**
  String get noticePushChannelSystem;

  /// No description provided for @noticePushChannelReply.
  ///
  /// In zh, this message translates to:
  /// **'回复'**
  String get noticePushChannelReply;

  /// No description provided for @noticePushChannelDesc.
  ///
  /// In zh, this message translates to:
  /// **'消息推送通知'**
  String get noticePushChannelDesc;

  /// No description provided for @noticePushChannelBackground.
  ///
  /// In zh, this message translates to:
  /// **'消息推送后台服务'**
  String get noticePushChannelBackground;

  /// No description provided for @noticePushChannelBackgroundDesc.
  ///
  /// In zh, this message translates to:
  /// **'保持消息检查'**
  String get noticePushChannelBackgroundDesc;

  /// No description provided for @noticePushNewMessages.
  ///
  /// In zh, this message translates to:
  /// **'{count} 条新消息'**
  String noticePushNewMessages(Object count);

  /// No description provided for @noticePushBatchTitle.
  ///
  /// In zh, this message translates to:
  /// **'{type}（{count} 条）'**
  String noticePushBatchTitle(Object count, Object type);

  /// No description provided for @noticePushReplyBody.
  ///
  /// In zh, this message translates to:
  /// **'{name} 回复了你：{content}'**
  String noticePushReplyBody(Object content, Object name);

  /// No description provided for @noticePushOpenNotificationSettings.
  ///
  /// In zh, this message translates to:
  /// **'打开系统通知设置'**
  String get noticePushOpenNotificationSettings;

  /// No description provided for @noticePushTest.
  ///
  /// In zh, this message translates to:
  /// **'发送测试通知'**
  String get noticePushTest;

  /// No description provided for @noticePushTestTitle.
  ///
  /// In zh, this message translates to:
  /// **'测试通知'**
  String get noticePushTestTitle;

  /// No description provided for @noticePushTestBody.
  ///
  /// In zh, this message translates to:
  /// **'消息推送已启用'**
  String get noticePushTestBody;

  /// No description provided for @noticePushTestSent.
  ///
  /// In zh, this message translates to:
  /// **'测试通知已发送'**
  String get noticePushTestSent;

  /// No description provided for @noticePushNoAccount.
  ///
  /// In zh, this message translates to:
  /// **'当前没有登录账号'**
  String get noticePushNoAccount;

  /// No description provided for @noticePushPermissionDenied.
  ///
  /// In zh, this message translates to:
  /// **'通知权限未授予，请在系统设置中允许'**
  String get noticePushPermissionDenied;

  /// No description provided for @noticePushBackgroundRunning.
  ///
  /// In zh, this message translates to:
  /// **'后台保活运行中'**
  String get noticePushBackgroundRunning;

  /// No description provided for @homeWidgetRecentReading.
  ///
  /// In zh, this message translates to:
  /// **'最近阅读'**
  String get homeWidgetRecentReading;

  /// No description provided for @homeWidgetEmptyFavorites.
  ///
  /// In zh, this message translates to:
  /// **'还没有收藏小说'**
  String get homeWidgetEmptyFavorites;

  /// No description provided for @homeWidgetEmptyUpdates.
  ///
  /// In zh, this message translates to:
  /// **'还没有最近更新'**
  String get homeWidgetEmptyUpdates;

  /// No description provided for @homeWidgetEmptyReading.
  ///
  /// In zh, this message translates to:
  /// **'还没有阅读记录'**
  String get homeWidgetEmptyReading;

  /// No description provided for @homeWidgetOpen.
  ///
  /// In zh, this message translates to:
  /// **'打开真白萌查看'**
  String get homeWidgetOpen;

  /// No description provided for @webDavRestoreLoginCookies.
  ///
  /// In zh, this message translates to:
  /// **'还原登录 Cookie'**
  String get webDavRestoreLoginCookies;

  /// No description provided for @webDavRestoreLoginCookiesHint.
  ///
  /// In zh, this message translates to:
  /// **'备份始终包含登录 Cookie；还原时本机已有可用登录的账号不会被覆盖。关闭后还原时完全不动本机登录 Cookie。'**
  String get webDavRestoreLoginCookiesHint;

  /// No description provided for @webDavRestoreLoginProtected.
  ///
  /// In zh, this message translates to:
  /// **'本机已有可用登录的账号会保留，不会被快照里的 Cookie 覆盖。'**
  String get webDavRestoreLoginProtected;

  /// No description provided for @webDavRestoreLoginDisabled.
  ///
  /// In zh, this message translates to:
  /// **'本次还原不会恢复登录 Cookie。'**
  String get webDavRestoreLoginDisabled;

  /// No description provided for @readerPaperFixedTurnBackground.
  ///
  /// In zh, this message translates to:
  /// **'翻页时固定背景图案'**
  String get readerPaperFixedTurnBackground;

  /// No description provided for @readerPaperFixedTurnBackgroundHint.
  ///
  /// In zh, this message translates to:
  /// **'仅覆盖、景深、平移生效。关闭：新页背景图案随翻页覆盖旧页；开启：背景图案固定不动（原样式）。'**
  String get readerPaperFixedTurnBackgroundHint;

  /// No description provided for @syncErrorCanceled.
  ///
  /// In zh, this message translates to:
  /// **'同步已取消'**
  String get syncErrorCanceled;

  /// No description provided for @syncLogStateCanceled.
  ///
  /// In zh, this message translates to:
  /// **'已取消'**
  String get syncLogStateCanceled;

  /// No description provided for @ohosBackgroundProtection.
  ///
  /// In zh, this message translates to:
  /// **'后台保护（鸿蒙实验性）'**
  String get ohosBackgroundProtection;

  /// No description provided for @ohosBackgroundHint.
  ///
  /// In zh, this message translates to:
  /// **'数据长时任务与画中画会增加耗电；常驻通知不能保证进程存活。下载与定位互斥，其他方式可叠加。'**
  String get ohosBackgroundHint;

  /// No description provided for @ohosBackgroundDownload.
  ///
  /// In zh, this message translates to:
  /// **'模拟下载'**
  String get ohosBackgroundDownload;

  /// No description provided for @ohosBackgroundDownloadHint.
  ///
  /// In zh, this message translates to:
  /// **'复用系统数据传输长时任务，与真实下载/同步共用任务；会显示后台运行卡。'**
  String get ohosBackgroundDownloadHint;

  /// No description provided for @ohosBackgroundLocation.
  ///
  /// In zh, this message translates to:
  /// **'模拟定位'**
  String get ohosBackgroundLocation;

  /// No description provided for @ohosBackgroundLocationHint.
  ///
  /// In zh, this message translates to:
  /// **'需要定位权限；不采集、不上传位置，仅用于系统后台保活。'**
  String get ohosBackgroundLocationHint;

  /// No description provided for @ohosBackgroundPip.
  ///
  /// In zh, this message translates to:
  /// **'模拟画中画'**
  String get ohosBackgroundPip;

  /// No description provided for @ohosBackgroundPipHint.
  ///
  /// In zh, this message translates to:
  /// **'设备支持时在后台显示小窗，用于保持进程存活。'**
  String get ohosBackgroundPipHint;

  /// No description provided for @ohosBackgroundNotification.
  ///
  /// In zh, this message translates to:
  /// **'常驻通知'**
  String get ohosBackgroundNotification;

  /// No description provided for @ohosBackgroundNotificationHint.
  ///
  /// In zh, this message translates to:
  /// **'只显示一条持续通知；不等同于长时任务，系统仍可能回收进程。'**
  String get ohosBackgroundNotificationHint;

  /// No description provided for @ohosBackgroundLocationDenied.
  ///
  /// In zh, this message translates to:
  /// **'未获得定位权限，未开启模拟定位'**
  String get ohosBackgroundLocationDenied;

  /// No description provided for @syncLogStateCanceling.
  ///
  /// In zh, this message translates to:
  /// **'正在取消'**
  String get syncLogStateCanceling;

  /// No description provided for @announcementEmpty.
  ///
  /// In zh, this message translates to:
  /// **'还没有公告'**
  String get announcementEmpty;

  /// No description provided for @announcementContentEmpty.
  ///
  /// In zh, this message translates to:
  /// **'公告内容为空'**
  String get announcementContentEmpty;

  /// No description provided for @retry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get retry;

  /// No description provided for @historyKindAnnouncement.
  ///
  /// In zh, this message translates to:
  /// **'公告'**
  String get historyKindAnnouncement;

  /// No description provided for @forum.
  ///
  /// In zh, this message translates to:
  /// **'论坛'**
  String get forum;

  /// No description provided for @forumSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索论坛'**
  String get forumSearchHint;

  /// No description provided for @forumPostSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索帖子标题'**
  String get forumPostSearchHint;

  /// No description provided for @forumPinned.
  ///
  /// In zh, this message translates to:
  /// **'置顶'**
  String get forumPinned;

  /// No description provided for @forumFollow.
  ///
  /// In zh, this message translates to:
  /// **'关注'**
  String get forumFollow;

  /// No description provided for @forumFollowed.
  ///
  /// In zh, this message translates to:
  /// **'已关注'**
  String get forumFollowed;

  /// No description provided for @forumOnlyAuthor.
  ///
  /// In zh, this message translates to:
  /// **'只看楼主'**
  String get forumOnlyAuthor;

  /// No description provided for @forumPost.
  ///
  /// In zh, this message translates to:
  /// **'帖子'**
  String get forumPost;

  /// No description provided for @forumSortReplies.
  ///
  /// In zh, this message translates to:
  /// **'按回复'**
  String get forumSortReplies;

  /// No description provided for @forumSortPublished.
  ///
  /// In zh, this message translates to:
  /// **'按发布'**
  String get forumSortPublished;

  /// No description provided for @forumNoForums.
  ///
  /// In zh, this message translates to:
  /// **'还没有论坛'**
  String get forumNoForums;

  /// No description provided for @forumNoPosts.
  ///
  /// In zh, this message translates to:
  /// **'还没有帖子'**
  String get forumNoPosts;

  /// No description provided for @forumNoComments.
  ///
  /// In zh, this message translates to:
  /// **'还没有评论'**
  String get forumNoComments;

  /// No description provided for @forumTypeChat.
  ///
  /// In zh, this message translates to:
  /// **'杂谈'**
  String get forumTypeChat;

  /// No description provided for @forumTypeWater.
  ///
  /// In zh, this message translates to:
  /// **'水贴'**
  String get forumTypeWater;

  /// No description provided for @forumTypeTranslation.
  ///
  /// In zh, this message translates to:
  /// **'翻译'**
  String get forumTypeTranslation;

  /// No description provided for @forumTypeCoin.
  ///
  /// In zh, this message translates to:
  /// **'撒币'**
  String get forumTypeCoin;

  /// No description provided for @forumRefinement.
  ///
  /// In zh, this message translates to:
  /// **'精华'**
  String get forumRefinement;

  /// No description provided for @loadMore.
  ///
  /// In zh, this message translates to:
  /// **'加载更多'**
  String get loadMore;

  /// No description provided for @historyKindForum.
  ///
  /// In zh, this message translates to:
  /// **'论坛'**
  String get historyKindForum;

  /// No description provided for @forumStatFollow.
  ///
  /// In zh, this message translates to:
  /// **'关注'**
  String get forumStatFollow;

  /// No description provided for @forumStatPosts.
  ///
  /// In zh, this message translates to:
  /// **'帖子'**
  String get forumStatPosts;

  /// No description provided for @forumStatViews.
  ///
  /// In zh, this message translates to:
  /// **'阅读'**
  String get forumStatViews;

  /// No description provided for @clearSearch.
  ///
  /// In zh, this message translates to:
  /// **'清除搜索'**
  String get clearSearch;

  /// No description provided for @like.
  ///
  /// In zh, this message translates to:
  /// **'点赞'**
  String get like;

  /// No description provided for @unlike.
  ///
  /// In zh, this message translates to:
  /// **'取消点赞'**
  String get unlike;

  /// No description provided for @rating.
  ///
  /// In zh, this message translates to:
  /// **'评分'**
  String get rating;

  /// No description provided for @collect.
  ///
  /// In zh, this message translates to:
  /// **'收藏'**
  String get collect;

  /// No description provided for @uncollect.
  ///
  /// In zh, this message translates to:
  /// **'取消收藏'**
  String get uncollect;

  /// No description provided for @share.
  ///
  /// In zh, this message translates to:
  /// **'分享'**
  String get share;

  /// No description provided for @rewardSuccess.
  ///
  /// In zh, this message translates to:
  /// **'打赏成功'**
  String get rewardSuccess;

  /// No description provided for @ratingHint.
  ///
  /// In zh, this message translates to:
  /// **'对 #顶楼 评分，会消耗自身积分'**
  String get ratingHint;

  /// No description provided for @ratingScore.
  ///
  /// In zh, this message translates to:
  /// **'金币评分'**
  String get ratingScore;

  /// No description provided for @ratingRange.
  ///
  /// In zh, this message translates to:
  /// **'评分范围 10~30'**
  String get ratingRange;

  /// No description provided for @ratingReason.
  ///
  /// In zh, this message translates to:
  /// **'理由'**
  String get ratingReason;

  /// No description provided for @ratingReasonHint.
  ///
  /// In zh, this message translates to:
  /// **'评分理由'**
  String get ratingReasonHint;

  /// No description provided for @ratingSendNotice.
  ///
  /// In zh, this message translates to:
  /// **'发送评分提醒'**
  String get ratingSendNotice;

  /// No description provided for @ratingSuccess.
  ///
  /// In zh, this message translates to:
  /// **'评分成功'**
  String get ratingSuccess;

  /// No description provided for @ratingFailed.
  ///
  /// In zh, this message translates to:
  /// **'评分失败'**
  String get ratingFailed;

  /// No description provided for @ratingReasonEmpty.
  ///
  /// In zh, this message translates to:
  /// **'请填写评分理由'**
  String get ratingReasonEmpty;

  /// No description provided for @novelFavorites.
  ///
  /// In zh, this message translates to:
  /// **'小说收藏'**
  String get novelFavorites;

  /// No description provided for @forumFavorites.
  ///
  /// In zh, this message translates to:
  /// **'论坛收藏'**
  String get forumFavorites;

  /// No description provided for @uncollectConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确定取消这个收藏吗？'**
  String get uncollectConfirm;

  /// No description provided for @syncPhasePublishing.
  ///
  /// In zh, this message translates to:
  /// **'发布最新备份'**
  String get syncPhasePublishing;

  /// No description provided for @syncCancelUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'当前阶段不可取消'**
  String get syncCancelUnavailable;

  /// No description provided for @paywallTitle.
  ///
  /// In zh, this message translates to:
  /// **'付费章节'**
  String get paywallTitle;

  /// No description provided for @paywallBookLabel.
  ///
  /// In zh, this message translates to:
  /// **'书名：'**
  String get paywallBookLabel;

  /// No description provided for @paywallChapterLabel.
  ///
  /// In zh, this message translates to:
  /// **'章节：'**
  String get paywallChapterLabel;

  /// No description provided for @payNow.
  ///
  /// In zh, this message translates to:
  /// **'立即打钱'**
  String get payNow;

  /// No description provided for @payConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'金币支付'**
  String get payConfirmTitle;

  /// No description provided for @payConfirmMessage.
  ///
  /// In zh, this message translates to:
  /// **'确定要支付 {cost} 金币吗？'**
  String payConfirmMessage(Object cost);

  /// No description provided for @readerLevelRequired.
  ///
  /// In zh, this message translates to:
  /// **'当前账号等级不足，需要等级 {level} 以上才能阅读'**
  String readerLevelRequired(int level);

  /// No description provided for @readerLevelRequiredUnknown.
  ///
  /// In zh, this message translates to:
  /// **'当前账号等级不足，暂时无法阅读本章'**
  String get readerLevelRequiredUnknown;

  /// No description provided for @forumNewPost.
  ///
  /// In zh, this message translates to:
  /// **'发帖'**
  String get forumNewPost;

  /// No description provided for @forumPostSettings.
  ///
  /// In zh, this message translates to:
  /// **'帖子设置'**
  String get forumPostSettings;

  /// No description provided for @forumPostEdit.
  ///
  /// In zh, this message translates to:
  /// **'编辑帖子'**
  String get forumPostEdit;

  /// No description provided for @forumPostTitleHint.
  ///
  /// In zh, this message translates to:
  /// **'请输入标题'**
  String get forumPostTitleHint;

  /// No description provided for @forumPostBodyHint.
  ///
  /// In zh, this message translates to:
  /// **'请输入正文'**
  String get forumPostBodyHint;

  /// No description provided for @forumPostType.
  ///
  /// In zh, this message translates to:
  /// **'分类'**
  String get forumPostType;

  /// No description provided for @forumPostTypeChat.
  ///
  /// In zh, this message translates to:
  /// **'杂谈'**
  String get forumPostTypeChat;

  /// No description provided for @forumPostTypeWater.
  ///
  /// In zh, this message translates to:
  /// **'水贴'**
  String get forumPostTypeWater;

  /// No description provided for @forumPostTypeTranslation.
  ///
  /// In zh, this message translates to:
  /// **'翻译'**
  String get forumPostTypeTranslation;

  /// No description provided for @forumPostTypeGiveaway.
  ///
  /// In zh, this message translates to:
  /// **'撒币'**
  String get forumPostTypeGiveaway;

  /// No description provided for @forumPostHb.
  ///
  /// In zh, this message translates to:
  /// **'撒币总额'**
  String get forumPostHb;

  /// No description provided for @forumPostSplit.
  ///
  /// In zh, this message translates to:
  /// **'分发人数'**
  String get forumPostSplit;

  /// No description provided for @forumPostRate.
  ///
  /// In zh, this message translates to:
  /// **'获得率'**
  String get forumPostRate;

  /// No description provided for @forumPostCost.
  ///
  /// In zh, this message translates to:
  /// **'门票'**
  String get forumPostCost;

  /// No description provided for @forumPostPublish.
  ///
  /// In zh, this message translates to:
  /// **'发布'**
  String get forumPostPublish;

  /// No description provided for @forumPostSave.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get forumPostSave;

  /// No description provided for @forumPostPublished.
  ///
  /// In zh, this message translates to:
  /// **'发帖成功'**
  String get forumPostPublished;

  /// No description provided for @forumPostTitleEmpty.
  ///
  /// In zh, this message translates to:
  /// **'标题不能为空'**
  String get forumPostTitleEmpty;

  /// No description provided for @forumPostBodyEmpty.
  ///
  /// In zh, this message translates to:
  /// **'正文不能为空'**
  String get forumPostBodyEmpty;

  /// No description provided for @forumPostCloseNotice.
  ///
  /// In zh, this message translates to:
  /// **'关闭消息'**
  String get forumPostCloseNotice;

  /// No description provided for @forumPostOpenNotice.
  ///
  /// In zh, this message translates to:
  /// **'打开消息'**
  String get forumPostOpenNotice;

  /// No description provided for @forumPostSetLevel.
  ///
  /// In zh, this message translates to:
  /// **'设置等级限制'**
  String get forumPostSetLevel;

  /// No description provided for @forumPostEditLevel.
  ///
  /// In zh, this message translates to:
  /// **'修改等级限制'**
  String get forumPostEditLevel;

  /// No description provided for @forumPostUnlimitLevel.
  ///
  /// In zh, this message translates to:
  /// **'解除等级限制'**
  String get forumPostUnlimitLevel;

  /// No description provided for @forumPostSetCost.
  ///
  /// In zh, this message translates to:
  /// **'设置付费限制'**
  String get forumPostSetCost;

  /// No description provided for @forumPostEditCost.
  ///
  /// In zh, this message translates to:
  /// **'修改付费限制'**
  String get forumPostEditCost;

  /// No description provided for @forumPostUnlimitCost.
  ///
  /// In zh, this message translates to:
  /// **'解除付费限制'**
  String get forumPostUnlimitCost;

  /// No description provided for @forumPostDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除帖子'**
  String get forumPostDelete;

  /// No description provided for @forumPostDeleteConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确定删除这个帖子吗？'**
  String get forumPostDeleteConfirm;

  /// No description provided for @forumPostDeleteSuccess.
  ///
  /// In zh, this message translates to:
  /// **'帖子已删除'**
  String get forumPostDeleteSuccess;

  /// No description provided for @forumPostLevelPrompt.
  ///
  /// In zh, this message translates to:
  /// **'限制等级（1~9）'**
  String get forumPostLevelPrompt;

  /// No description provided for @forumPostCostPrompt.
  ///
  /// In zh, this message translates to:
  /// **'付费积分'**
  String get forumPostCostPrompt;

  /// No description provided for @draftRestore.
  ///
  /// In zh, this message translates to:
  /// **'缓存救我'**
  String get draftRestore;

  /// No description provided for @draftRestoreConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确定要用缓存内容覆盖当前内容？'**
  String get draftRestoreConfirm;

  /// No description provided for @draftNoCache.
  ///
  /// In zh, this message translates to:
  /// **'没有缓存'**
  String get draftNoCache;

  /// No description provided for @readerSettingsLocal.
  ///
  /// In zh, this message translates to:
  /// **'本地设置'**
  String get readerSettingsLocal;

  /// No description provided for @readerSettingsOnline.
  ///
  /// In zh, this message translates to:
  /// **'在线设置'**
  String get readerSettingsOnline;

  /// No description provided for @readerSettingsOnlineHint.
  ///
  /// In zh, this message translates to:
  /// **'在线设置保存到站点账号，不影响本地阅读设置。'**
  String get readerSettingsOnlineHint;

  /// No description provided for @save.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get save;

  /// No description provided for @submit.
  ///
  /// In zh, this message translates to:
  /// **'提交'**
  String get submit;

  /// No description provided for @siteFormNoOptions.
  ///
  /// In zh, this message translates to:
  /// **'暂无可选项'**
  String get siteFormNoOptions;

  /// No description provided for @siteFormRequired.
  ///
  /// In zh, this message translates to:
  /// **'请填写'**
  String get siteFormRequired;

  /// No description provided for @add.
  ///
  /// In zh, this message translates to:
  /// **'新增'**
  String get add;

  /// No description provided for @search.
  ///
  /// In zh, this message translates to:
  /// **'搜索'**
  String get search;

  /// No description provided for @myItems.
  ///
  /// In zh, this message translates to:
  /// **'我的物品'**
  String get myItems;

  /// No description provided for @myItemsSort.
  ///
  /// In zh, this message translates to:
  /// **'排序'**
  String get myItemsSort;

  /// No description provided for @myItemsQuantity.
  ///
  /// In zh, this message translates to:
  /// **'数量'**
  String get myItemsQuantity;

  /// No description provided for @useAll.
  ///
  /// In zh, this message translates to:
  /// **'全部使用'**
  String get useAll;

  /// No description provided for @noItems.
  ///
  /// In zh, this message translates to:
  /// **'暂无物品'**
  String get noItems;

  /// No description provided for @myStyles.
  ///
  /// In zh, this message translates to:
  /// **'我的样式'**
  String get myStyles;

  /// No description provided for @noStyles.
  ///
  /// In zh, this message translates to:
  /// **'暂无样式'**
  String get noStyles;

  /// No description provided for @noRecords.
  ///
  /// In zh, this message translates to:
  /// **'暂无记录'**
  String get noRecords;

  /// No description provided for @editPrice.
  ///
  /// In zh, this message translates to:
  /// **'修改价格'**
  String get editPrice;

  /// No description provided for @price.
  ///
  /// In zh, this message translates to:
  /// **'价格'**
  String get price;

  /// No description provided for @itemAuction.
  ///
  /// In zh, this message translates to:
  /// **'道具拍卖'**
  String get itemAuction;

  /// No description provided for @styleAuction.
  ///
  /// In zh, this message translates to:
  /// **'样式拍卖'**
  String get styleAuction;

  /// No description provided for @authApply.
  ///
  /// In zh, this message translates to:
  /// **'权限申请'**
  String get authApply;

  /// No description provided for @novelApply.
  ///
  /// In zh, this message translates to:
  /// **'小说申请'**
  String get novelApply;

  /// No description provided for @forumApply.
  ///
  /// In zh, this message translates to:
  /// **'论坛申请'**
  String get forumApply;

  /// No description provided for @unsealApply.
  ///
  /// In zh, this message translates to:
  /// **'解封申请'**
  String get unsealApply;

  /// No description provided for @myReports.
  ///
  /// In zh, this message translates to:
  /// **'我的举报'**
  String get myReports;

  /// No description provided for @myApplications.
  ///
  /// In zh, this message translates to:
  /// **'我的申请'**
  String get myApplications;

  /// No description provided for @forumPaywallTitle.
  ///
  /// In zh, this message translates to:
  /// **'付费帖子'**
  String get forumPaywallTitle;

  /// No description provided for @forumPaywallPostLabel.
  ///
  /// In zh, this message translates to:
  /// **'帖子：'**
  String get forumPaywallPostLabel;

  /// No description provided for @forumPaywallCostPrefix.
  ///
  /// In zh, this message translates to:
  /// **'购买本帖将消耗'**
  String get forumPaywallCostPrefix;

  /// No description provided for @autoCleanImage.
  ///
  /// In zh, this message translates to:
  /// **'自动清理图片'**
  String get autoCleanImage;

  /// No description provided for @autoCleanImageHint.
  ///
  /// In zh, this message translates to:
  /// **'超过设定时间未查看的图片缓存会自动删除'**
  String get autoCleanImageHint;

  /// No description provided for @autoCleanImageInterval.
  ///
  /// In zh, this message translates to:
  /// **'自动清理间隔'**
  String get autoCleanImageInterval;

  /// No description provided for @sixHours.
  ///
  /// In zh, this message translates to:
  /// **'6 小时'**
  String get sixHours;

  /// No description provided for @twelveHours.
  ///
  /// In zh, this message translates to:
  /// **'12 小时'**
  String get twelveHours;

  /// No description provided for @oneDay.
  ///
  /// In zh, this message translates to:
  /// **'1 天'**
  String get oneDay;

  /// No description provided for @threeDays.
  ///
  /// In zh, this message translates to:
  /// **'3 天'**
  String get threeDays;

  /// No description provided for @sevenDays.
  ///
  /// In zh, this message translates to:
  /// **'7 天'**
  String get sevenDays;

  /// No description provided for @fifteenDays.
  ///
  /// In zh, this message translates to:
  /// **'15 天'**
  String get fifteenDays;

  /// No description provided for @thirtyDays.
  ///
  /// In zh, this message translates to:
  /// **'30 天'**
  String get thirtyDays;

  /// No description provided for @webDavQrImport.
  ///
  /// In zh, this message translates to:
  /// **'扫码导入'**
  String get webDavQrImport;

  /// No description provided for @webDavQrExport.
  ///
  /// In zh, this message translates to:
  /// **'导出二维码'**
  String get webDavQrExport;

  /// No description provided for @webDavQrTitle.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 配置二维码'**
  String get webDavQrTitle;

  /// No description provided for @webDavQrPin.
  ///
  /// In zh, this message translates to:
  /// **'验证码'**
  String get webDavQrPin;

  /// No description provided for @webDavQrWarning.
  ///
  /// In zh, this message translates to:
  /// **'包含 WebDAV 地址、用户名、密码和同步密码，请勿截图或分享；另一台设备扫描后需要输入上方验证码。'**
  String get webDavQrWarning;

  /// No description provided for @webDavQrScanTitle.
  ///
  /// In zh, this message translates to:
  /// **'扫描 WebDAV 二维码'**
  String get webDavQrScanTitle;

  /// No description provided for @webDavQrScanHint.
  ///
  /// In zh, this message translates to:
  /// **'将摄像头对准另一台设备上的 WebDAV 配置二维码'**
  String get webDavQrScanHint;

  /// No description provided for @webDavQrPinPrompt.
  ///
  /// In zh, this message translates to:
  /// **'输入 6 位验证码'**
  String get webDavQrPinPrompt;

  /// No description provided for @webDavQrPinHint.
  ///
  /// In zh, this message translates to:
  /// **'请输入另一台设备显示的验证码'**
  String get webDavQrPinHint;

  /// No description provided for @webDavQrInvalid.
  ///
  /// In zh, this message translates to:
  /// **'不是有效的 WebDAV 配置二维码'**
  String get webDavQrInvalid;

  /// No description provided for @webDavQrWrongPin.
  ///
  /// In zh, this message translates to:
  /// **'验证码错误，或二维码已损坏'**
  String get webDavQrWrongPin;

  /// No description provided for @webDavQrUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'二维码版本过新，请更新应用'**
  String get webDavQrUnsupported;

  /// No description provided for @webDavQrMalformed.
  ///
  /// In zh, this message translates to:
  /// **'二维码内容损坏'**
  String get webDavQrMalformed;

  /// No description provided for @webDavQrCameraUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'摄像头不可用'**
  String get webDavQrCameraUnavailable;

  /// No description provided for @webDavQrImportConfirm.
  ///
  /// In zh, this message translates to:
  /// **'导入 WebDAV 配置？'**
  String get webDavQrImportConfirm;

  /// No description provided for @webDavQrImportConfirmHint.
  ///
  /// In zh, this message translates to:
  /// **'将使用二维码中的地址、用户名、密码和同步密码；其他同步设置保持不变。'**
  String get webDavQrImportConfirmHint;

  /// No description provided for @webDavQrImported.
  ///
  /// In zh, this message translates to:
  /// **'已导入 WebDAV 配置'**
  String get webDavQrImported;

  /// No description provided for @webDavQrCopyPin.
  ///
  /// In zh, this message translates to:
  /// **'复制验证码'**
  String get webDavQrCopyPin;

  /// No description provided for @webDavQrCopied.
  ///
  /// In zh, this message translates to:
  /// **'已复制验证码'**
  String get webDavQrCopied;

  /// No description provided for @importAction.
  ///
  /// In zh, this message translates to:
  /// **'导入'**
  String get importAction;

  /// No description provided for @pinShortcutAction.
  ///
  /// In zh, this message translates to:
  /// **'添加到桌面'**
  String get pinShortcutAction;

  /// No description provided for @pinShortcutSent.
  ///
  /// In zh, this message translates to:
  /// **'已请求添加到桌面'**
  String get pinShortcutSent;

  /// No description provided for @pinShortcutFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法添加桌面快捷方式'**
  String get pinShortcutFailed;

  /// No description provided for @homeWidgetForumFavorites.
  ///
  /// In zh, this message translates to:
  /// **'论坛收藏 · 论坛'**
  String get homeWidgetForumFavorites;

  /// No description provided for @homeWidgetPostFavorites.
  ///
  /// In zh, this message translates to:
  /// **'论坛收藏 · 帖子'**
  String get homeWidgetPostFavorites;

  /// No description provided for @homeWidgetEmptyForumFavorites.
  ///
  /// In zh, this message translates to:
  /// **'还没有收藏论坛'**
  String get homeWidgetEmptyForumFavorites;

  /// No description provided for @homeWidgetEmptyPostFavorites.
  ///
  /// In zh, this message translates to:
  /// **'还没有收藏帖子'**
  String get homeWidgetEmptyPostFavorites;

  /// No description provided for @readerSpacing.
  ///
  /// In zh, this message translates to:
  /// **'间距'**
  String get readerSpacing;

  /// No description provided for @readerPageTurnReduceMotionOpen.
  ///
  /// In zh, this message translates to:
  /// **'前往无动画设置'**
  String get readerPageTurnReduceMotionOpen;

  /// No description provided for @readerPageTurnReduceMotionHint.
  ///
  /// In zh, this message translates to:
  /// **'已开启「无动画模式」，请在「更多 → 设置 → 无动画模式」中关闭'**
  String get readerPageTurnReduceMotionHint;

  /// No description provided for @readerLineHeight.
  ///
  /// In zh, this message translates to:
  /// **'行高'**
  String get readerLineHeight;

  /// No description provided for @readerFont.
  ///
  /// In zh, this message translates to:
  /// **'字体'**
  String get readerFont;

  /// No description provided for @readerFontSystem.
  ///
  /// In zh, this message translates to:
  /// **'系统默认'**
  String get readerFontSystem;

  /// No description provided for @readerFontCustom.
  ///
  /// In zh, this message translates to:
  /// **'导入的字体'**
  String get readerFontCustom;

  /// No description provided for @readerFontImport.
  ///
  /// In zh, this message translates to:
  /// **'导入字体文件（.ttf / .otf）'**
  String get readerFontImport;

  /// No description provided for @readerFontRemove.
  ///
  /// In zh, this message translates to:
  /// **'删除已导入的字体'**
  String get readerFontRemove;

  /// No description provided for @readerAutoDownload.
  ///
  /// In zh, this message translates to:
  /// **'自动下载读过的章节'**
  String get readerAutoDownload;

  /// No description provided for @readerAutoDownloadHint.
  ///
  /// In zh, this message translates to:
  /// **'打开章节时保存到「下载」，没有网络也能重看'**
  String get readerAutoDownloadHint;

  /// No description provided for @appLinks.
  ///
  /// In zh, this message translates to:
  /// **'用本应用打开真白萌链接'**
  String get appLinks;

  /// No description provided for @appLinksEnabledHint.
  ///
  /// In zh, this message translates to:
  /// **'已开启：在其他应用点击 masiro.me、masi.ro 链接会直接进入本应用'**
  String get appLinksEnabledHint;

  /// No description provided for @appLinksDisabledHint.
  ///
  /// In zh, this message translates to:
  /// **'未开启：点击进入系统设置，打开「打开支持的链接」，再在「添加链接」里勾选全部网址'**
  String get appLinksDisabledHint;

  /// No description provided for @appLinksUnknownHint.
  ///
  /// In zh, this message translates to:
  /// **'在其他应用点击 masiro.me、masi.ro 链接时可选择本应用；点击进入系统设置'**
  String get appLinksUnknownHint;

  /// No description provided for @appLinksOpenFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法打开系统设置'**
  String get appLinksOpenFailed;

  /// No description provided for @settingsGroupAppearance.
  ///
  /// In zh, this message translates to:
  /// **'外观与语言'**
  String get settingsGroupAppearance;

  /// No description provided for @settingsGroupReading.
  ///
  /// In zh, this message translates to:
  /// **'阅读'**
  String get settingsGroupReading;

  /// No description provided for @settingsGroupNavigation.
  ///
  /// In zh, this message translates to:
  /// **'首页与导航'**
  String get settingsGroupNavigation;

  /// No description provided for @settingsGroupLinks.
  ///
  /// In zh, this message translates to:
  /// **'链接'**
  String get settingsGroupLinks;

  /// No description provided for @settingsGroupAccount.
  ///
  /// In zh, this message translates to:
  /// **'账号与通知'**
  String get settingsGroupAccount;

  /// No description provided for @settingsGroupData.
  ///
  /// In zh, this message translates to:
  /// **'数据与维护'**
  String get settingsGroupData;

  /// No description provided for @readerOther.
  ///
  /// In zh, this message translates to:
  /// **'其他'**
  String get readerOther;

  /// No description provided for @readerPageTurnInstant.
  ///
  /// In zh, this message translates to:
  /// **'无动画'**
  String get readerPageTurnInstant;

  /// No description provided for @readerPageTurnInstantHint.
  ///
  /// In zh, this message translates to:
  /// **'点击和滑动都直接换页。要关闭全部动画，请到「更多 → 设置 → 无动画模式」'**
  String get readerPageTurnInstantHint;

  /// No description provided for @favoritesSortRecentRead.
  ///
  /// In zh, this message translates to:
  /// **'按阅读记录'**
  String get favoritesSortRecentRead;

  /// No description provided for @favoritesSortUpdated.
  ///
  /// In zh, this message translates to:
  /// **'按更新时间'**
  String get favoritesSortUpdated;

  /// No description provided for @favoritesSortTitle.
  ///
  /// In zh, this message translates to:
  /// **'按书名'**
  String get favoritesSortTitle;

  /// No description provided for @favoritesSortSite.
  ///
  /// In zh, this message translates to:
  /// **'站点顺序'**
  String get favoritesSortSite;

  /// No description provided for @favoritesFilterAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get favoritesFilterAll;

  /// No description provided for @favoritesFilterRead.
  ///
  /// In zh, this message translates to:
  /// **'读过'**
  String get favoritesFilterRead;

  /// No description provided for @favoritesFilterUnread.
  ///
  /// In zh, this message translates to:
  /// **'没读过'**
  String get favoritesFilterUnread;

  /// No description provided for @favoritesCount.
  ///
  /// In zh, this message translates to:
  /// **'共 {count}'**
  String favoritesCount(int count);

  /// No description provided for @settingsNovelDetailBackground.
  ///
  /// In zh, this message translates to:
  /// **'小说详情页封面背景'**
  String get settingsNovelDetailBackground;

  /// No description provided for @settingsNovelDetailBackgroundHint.
  ///
  /// In zh, this message translates to:
  /// **'开启后详情页顶部显示封面背景；关闭后恢复普通页面'**
  String get settingsNovelDetailBackgroundHint;

  /// No description provided for @settingsNovelDetailBackgroundTop.
  ///
  /// In zh, this message translates to:
  /// **'详情页背景延伸到顶栏'**
  String get settingsNovelDetailBackgroundTop;

  /// No description provided for @settingsNovelDetailBackgroundTopHint.
  ///
  /// In zh, this message translates to:
  /// **'开启后状态栏和顶栏显示封面背景，顶栏文字和状态图标变白'**
  String get settingsNovelDetailBackgroundTopHint;

  /// No description provided for @settingsEinkPageFlash.
  ///
  /// In zh, this message translates to:
  /// **'电子书翻页闪烁'**
  String get settingsEinkPageFlash;

  /// No description provided for @settingsEinkPageFlashHint.
  ///
  /// In zh, this message translates to:
  /// **'每次翻页后全屏闪白一次，适合墨水屏'**
  String get settingsEinkPageFlashHint;

  /// No description provided for @chapterExpandAll.
  ///
  /// In zh, this message translates to:
  /// **'全部展开'**
  String get chapterExpandAll;

  /// No description provided for @chapterCollapseAll.
  ///
  /// In zh, this message translates to:
  /// **'全部收起'**
  String get chapterCollapseAll;

  /// No description provided for @chapterReverseOrder.
  ///
  /// In zh, this message translates to:
  /// **'倒序排列'**
  String get chapterReverseOrder;

  /// No description provided for @chapterRestoreOrder.
  ///
  /// In zh, this message translates to:
  /// **'正序排列'**
  String get chapterRestoreOrder;

  /// No description provided for @backToTop.
  ///
  /// In zh, this message translates to:
  /// **'返回顶部'**
  String get backToTop;

  /// No description provided for @updatePopupTitle.
  ///
  /// In zh, this message translates to:
  /// **'更新内容'**
  String get updatePopupTitle;

  /// No description provided for @updatePopupDontRemind.
  ///
  /// In zh, this message translates to:
  /// **'之后不再提醒'**
  String get updatePopupDontRemind;

  /// No description provided for @settingsUpdatePopupTitle.
  ///
  /// In zh, this message translates to:
  /// **'更新内容弹窗'**
  String get settingsUpdatePopupTitle;

  /// No description provided for @settingsUpdatePopupStatusOn.
  ///
  /// In zh, this message translates to:
  /// **'当前：新版本首次打开时提醒'**
  String get settingsUpdatePopupStatusOn;

  /// No description provided for @settingsUpdatePopupStatusOff.
  ///
  /// In zh, this message translates to:
  /// **'当前：已开启之后不再提醒'**
  String get settingsUpdatePopupStatusOff;

  /// No description provided for @settingsUpdatePopupResetAction.
  ///
  /// In zh, this message translates to:
  /// **'重置'**
  String get settingsUpdatePopupResetAction;

  /// No description provided for @settingsUpdatePopupResetConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'重置更新内容提醒'**
  String get settingsUpdatePopupResetConfirmTitle;

  /// No description provided for @settingsUpdatePopupResetConfirmMessage.
  ///
  /// In zh, this message translates to:
  /// **'重置后当前版本不会补弹；下个新版本首次打开时会重新显示更新内容。'**
  String get settingsUpdatePopupResetConfirmMessage;

  /// No description provided for @settingsUpdatePopupResetDone.
  ///
  /// In zh, this message translates to:
  /// **'已重置更新内容提醒'**
  String get settingsUpdatePopupResetDone;

  /// No description provided for @updateGithubDownload.
  ///
  /// In zh, this message translates to:
  /// **'GitHub 下载'**
  String get updateGithubDownload;

  /// No description provided for @updateInAppDownload.
  ///
  /// In zh, this message translates to:
  /// **'软件内下载'**
  String get updateInAppDownload;

  /// No description provided for @updateNoMatchingAsset.
  ///
  /// In zh, this message translates to:
  /// **'当前平台未找到对应安装包，请使用 GitHub 下载'**
  String get updateNoMatchingAsset;

  /// No description provided for @updateDownloading.
  ///
  /// In zh, this message translates to:
  /// **'正在下载更新'**
  String get updateDownloading;

  /// No description provided for @updateVerifying.
  ///
  /// In zh, this message translates to:
  /// **'正在校验安装包'**
  String get updateVerifying;

  /// No description provided for @updateDownloadComplete.
  ///
  /// In zh, this message translates to:
  /// **'下载完成，正在打开安装包'**
  String get updateDownloadComplete;

  /// No description provided for @updateVerifyFailed.
  ///
  /// In zh, this message translates to:
  /// **'安装包校验失败，请重新下载'**
  String get updateVerifyFailed;

  /// No description provided for @updateOpenFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法打开下载的文件，请手动选择打开方式'**
  String get updateOpenFailed;

  /// No description provided for @copyText.
  ///
  /// In zh, this message translates to:
  /// **'复制'**
  String get copyText;

  /// No description provided for @selectAll.
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get selectAll;

  /// No description provided for @searchInChapter.
  ///
  /// In zh, this message translates to:
  /// **'文内搜索'**
  String get searchInChapter;

  /// No description provided for @searchWeb.
  ///
  /// In zh, this message translates to:
  /// **'网络搜索'**
  String get searchWeb;

  /// No description provided for @searchInChapterHint.
  ///
  /// In zh, this message translates to:
  /// **'输入关键词搜索本章'**
  String get searchInChapterHint;

  /// No description provided for @searchInChapterEmpty.
  ///
  /// In zh, this message translates to:
  /// **'没有找到匹配内容'**
  String get searchInChapterEmpty;

  /// No description provided for @boundaryNextChapter.
  ///
  /// In zh, this message translates to:
  /// **'下一章'**
  String get boundaryNextChapter;

  /// No description provided for @boundaryPreviousChapter.
  ///
  /// In zh, this message translates to:
  /// **'上一章'**
  String get boundaryPreviousChapter;

  /// No description provided for @boundaryEnter.
  ///
  /// In zh, this message translates to:
  /// **'进入'**
  String get boundaryEnter;

  /// No description provided for @boundaryReleaseEnter.
  ///
  /// In zh, this message translates to:
  /// **'松开进入'**
  String get boundaryReleaseEnter;

  /// No description provided for @boundaryPullLeftEnter.
  ///
  /// In zh, this message translates to:
  /// **'左拉进入'**
  String get boundaryPullLeftEnter;

  /// No description provided for @boundaryPullRightEnter.
  ///
  /// In zh, this message translates to:
  /// **'右拉进入'**
  String get boundaryPullRightEnter;

  /// No description provided for @boundaryPullUpEnter.
  ///
  /// In zh, this message translates to:
  /// **'上拉进入'**
  String get boundaryPullUpEnter;

  /// No description provided for @boundaryPullDownEnter.
  ///
  /// In zh, this message translates to:
  /// **'下拉进入'**
  String get boundaryPullDownEnter;

  /// No description provided for @boundaryPullLeftStay.
  ///
  /// In zh, this message translates to:
  /// **'左拉维持'**
  String get boundaryPullLeftStay;

  /// No description provided for @boundaryPullRightStay.
  ///
  /// In zh, this message translates to:
  /// **'右拉维持'**
  String get boundaryPullRightStay;

  /// No description provided for @boundaryPullUpStay.
  ///
  /// In zh, this message translates to:
  /// **'上拉维持'**
  String get boundaryPullUpStay;

  /// No description provided for @boundaryPullDownStay.
  ///
  /// In zh, this message translates to:
  /// **'下拉维持'**
  String get boundaryPullDownStay;

  /// No description provided for @boundaryInThisChapter.
  ///
  /// In zh, this message translates to:
  /// **'在本章'**
  String get boundaryInThisChapter;

  /// No description provided for @boundaryAboutToSwitch.
  ///
  /// In zh, this message translates to:
  /// **'即将切换'**
  String get boundaryAboutToSwitch;

  /// No description provided for @boundarySwitching.
  ///
  /// In zh, this message translates to:
  /// **'正在切换'**
  String get boundarySwitching;

  /// No description provided for @favoritesView.
  ///
  /// In zh, this message translates to:
  /// **'显示方式'**
  String get favoritesView;

  /// No description provided for @favoritesViewCard.
  ///
  /// In zh, this message translates to:
  /// **'卡片'**
  String get favoritesViewCard;

  /// No description provided for @favoritesViewList.
  ///
  /// In zh, this message translates to:
  /// **'列表'**
  String get favoritesViewList;

  /// No description provided for @favoritesViewGrid.
  ///
  /// In zh, this message translates to:
  /// **'封面网格'**
  String get favoritesViewGrid;

  /// No description provided for @selectionCount.
  ///
  /// In zh, this message translates to:
  /// **'已选 {count}'**
  String selectionCount(String count);

  /// No description provided for @clearSelection.
  ///
  /// In zh, this message translates to:
  /// **'取消全选'**
  String get clearSelection;

  /// No description provided for @uncollectSelectedConfirm.
  ///
  /// In zh, this message translates to:
  /// **'将 {count} 项移出收藏？'**
  String uncollectSelectedConfirm(String count);

  /// No description provided for @uncollectSelectedPartial.
  ///
  /// In zh, this message translates to:
  /// **'{failed} 项取消收藏失败，已保留选中'**
  String uncollectSelectedPartial(String failed);

  /// No description provided for @novelTypeOriginal.
  ///
  /// In zh, this message translates to:
  /// **'原创'**
  String get novelTypeOriginal;

  /// No description provided for @novelTypeTranslated.
  ///
  /// In zh, this message translates to:
  /// **'翻译'**
  String get novelTypeTranslated;

  /// No description provided for @novelUpdated.
  ///
  /// In zh, this message translates to:
  /// **'更新'**
  String get novelUpdated;

  /// No description provided for @novelStatComments.
  ///
  /// In zh, this message translates to:
  /// **'评论'**
  String get novelStatComments;

  /// No description provided for @novelStatLikes.
  ///
  /// In zh, this message translates to:
  /// **'点赞'**
  String get novelStatLikes;

  /// No description provided for @novelStatCollections.
  ///
  /// In zh, this message translates to:
  /// **'收藏'**
  String get novelStatCollections;

  /// No description provided for @novelStatViews.
  ///
  /// In zh, this message translates to:
  /// **'阅读'**
  String get novelStatViews;

  /// No description provided for @novelSource.
  ///
  /// In zh, this message translates to:
  /// **'原作'**
  String get novelSource;

  /// No description provided for @novelStatusOngoing.
  ///
  /// In zh, this message translates to:
  /// **'连载中'**
  String get novelStatusOngoing;

  /// No description provided for @novelStatusCompleted.
  ///
  /// In zh, this message translates to:
  /// **'已完结'**
  String get novelStatusCompleted;

  /// No description provided for @novelOrderCollections.
  ///
  /// In zh, this message translates to:
  /// **'按收藏数'**
  String get novelOrderCollections;

  /// No description provided for @novelOrderWords.
  ///
  /// In zh, this message translates to:
  /// **'按字数'**
  String get novelOrderWords;

  /// No description provided for @novelLength.
  ///
  /// In zh, this message translates to:
  /// **'字数'**
  String get novelLength;

  /// No description provided for @novelLengthValue.
  ///
  /// In zh, this message translates to:
  /// **'{words} 字 · 共 {chapters} 话'**
  String novelLengthValue(String words, String chapters);

  /// No description provided for @readerWritingMode.
  ///
  /// In zh, this message translates to:
  /// **'文字方向'**
  String get readerWritingMode;

  /// No description provided for @readerWritingModeHorizontal.
  ///
  /// In zh, this message translates to:
  /// **'横排'**
  String get readerWritingModeHorizontal;

  /// No description provided for @readerWritingModeVertical.
  ///
  /// In zh, this message translates to:
  /// **'竖排'**
  String get readerWritingModeVertical;

  /// No description provided for @readerDirectionVerticalWritingHint.
  ///
  /// In zh, this message translates to:
  /// **'竖排时只能左右翻页，列的顺序与翻页方向一致'**
  String get readerDirectionVerticalWritingHint;

  /// No description provided for @systemLibraryMissingTitle.
  ///
  /// In zh, this message translates to:
  /// **'缺少系统组件'**
  String get systemLibraryMissingTitle;

  /// No description provided for @systemLibraryMpv.
  ///
  /// In zh, this message translates to:
  /// **'• libmpv：朗读（TTS）无法播放声音。'**
  String get systemLibraryMpv;

  /// No description provided for @systemLibraryEspeak.
  ///
  /// In zh, this message translates to:
  /// **'• espeak-ng：朗读的「系统引擎」不可用，在线语音不受影响。'**
  String get systemLibraryEspeak;

  /// No description provided for @systemLibraryXdgOpen.
  ///
  /// In zh, this message translates to:
  /// **'• xdg-open：无法自动打开下载好的更新文件。'**
  String get systemLibraryXdgOpen;

  /// No description provided for @systemLibraryOthersFine.
  ///
  /// In zh, this message translates to:
  /// **'其它功能不受影响。'**
  String get systemLibraryOthersFine;

  /// No description provided for @systemLibraryInstallHint.
  ///
  /// In zh, this message translates to:
  /// **'在终端执行以下命令，然后重新启动应用：'**
  String get systemLibraryInstallHint;

  /// No description provided for @systemLibraryInstallGeneric.
  ///
  /// In zh, this message translates to:
  /// **'请用系统的软件包管理器安装以上组件，然后重新启动应用。'**
  String get systemLibraryInstallGeneric;

  /// No description provided for @systemLibraryShowInstall.
  ///
  /// In zh, this message translates to:
  /// **'查看安装方法'**
  String get systemLibraryShowInstall;

  /// No description provided for @novelDetailCachedAt.
  ///
  /// In zh, this message translates to:
  /// **'显示的是 {time} 保存的内容'**
  String novelDetailCachedAt(String time);

  /// No description provided for @readerExitTitle.
  ///
  /// In zh, this message translates to:
  /// **'退出阅读'**
  String get readerExitTitle;

  /// No description provided for @readerExitMessage.
  ///
  /// In zh, this message translates to:
  /// **'要退出阅读模式吗？阅读进度会自动保存。'**
  String get readerExitMessage;

  /// No description provided for @readerOpenNovelDetail.
  ///
  /// In zh, this message translates to:
  /// **'小说详情'**
  String get readerOpenNovelDetail;

  /// No description provided for @readerLiked.
  ///
  /// In zh, this message translates to:
  /// **'已点赞'**
  String get readerLiked;

  /// No description provided for @readerUnliked.
  ///
  /// In zh, this message translates to:
  /// **'已取消点赞'**
  String get readerUnliked;

  /// No description provided for @readerReward.
  ///
  /// In zh, this message translates to:
  /// **'打赏'**
  String get readerReward;

  /// No description provided for @siteRanking.
  ///
  /// In zh, this message translates to:
  /// **'排行榜'**
  String get siteRanking;

  /// No description provided for @siteGacha.
  ///
  /// In zh, this message translates to:
  /// **'扭蛋'**
  String get siteGacha;

  /// No description provided for @giveawayTotal.
  ///
  /// In zh, this message translates to:
  /// **'总金币'**
  String get giveawayTotal;

  /// No description provided for @giveawayCount.
  ///
  /// In zh, this message translates to:
  /// **'发放数量'**
  String get giveawayCount;

  /// No description provided for @giveawayEach.
  ///
  /// In zh, this message translates to:
  /// **'每份'**
  String get giveawayEach;

  /// No description provided for @giveawayRate.
  ///
  /// In zh, this message translates to:
  /// **'获得率'**
  String get giveawayRate;

  /// No description provided for @giveawayRemaining.
  ///
  /// In zh, this message translates to:
  /// **'剩余数量'**
  String get giveawayRemaining;

  /// No description provided for @giveawayWon.
  ///
  /// In zh, this message translates to:
  /// **'获得 {amount}'**
  String giveawayWon(String amount);

  /// No description provided for @readerMoreComments.
  ///
  /// In zh, this message translates to:
  /// **'加载更多评论'**
  String get readerMoreComments;

  /// No description provided for @readerShowEndComments.
  ///
  /// In zh, this message translates to:
  /// **'章末评论区'**
  String get readerShowEndComments;

  /// No description provided for @readerShowEndCommentsHint.
  ///
  /// In zh, this message translates to:
  /// **'在每章最后显示评论'**
  String get readerShowEndCommentsHint;

  /// No description provided for @readerEndCommentsClosed.
  ///
  /// In zh, this message translates to:
  /// **'已关闭，可在阅读设置中重新打开'**
  String get readerEndCommentsClosed;

  /// No description provided for @desktopAutostart.
  ///
  /// In zh, this message translates to:
  /// **'开机自动启动'**
  String get desktopAutostart;

  /// No description provided for @desktopAutostartHint.
  ///
  /// In zh, this message translates to:
  /// **'登录系统后自动打开真白萌。'**
  String get desktopAutostartHint;

  /// No description provided for @userPageNotFound.
  ///
  /// In zh, this message translates to:
  /// **'没有找到「{name}」的用户主页'**
  String userPageNotFound(String name);

  /// No description provided for @novelReadCache.
  ///
  /// In zh, this message translates to:
  /// **'读过自动保存的章节'**
  String get novelReadCache;

  /// No description provided for @downloadedNovels.
  ///
  /// In zh, this message translates to:
  /// **'已下载的小说'**
  String get downloadedNovels;

  /// No description provided for @downloadedNovelsHint.
  ///
  /// In zh, this message translates to:
  /// **'手动下载的不算缓存，只能在下载管理里删除'**
  String get downloadedNovelsHint;

  /// No description provided for @manage.
  ///
  /// In zh, this message translates to:
  /// **'管理'**
  String get manage;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when language+script+country codes are specified.
  switch (locale.toString()) {
    case 'zh_Hant_HK':
      return AppLocalizationsZhHantHk();
    case 'zh_Hant_TW':
      return AppLocalizationsZhHantTw();
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}

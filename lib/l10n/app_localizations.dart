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
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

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
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
    Locale.fromSubtags(languageCode: 'zh', countryCode: 'HK', scriptCode: 'Hant'),
    Locale.fromSubtags(languageCode: 'zh', countryCode: 'TW', scriptCode: 'Hant')
  ];

  /// No description provided for @home.
  ///
  /// In zh, this message translates to:
  /// **'首页'**
  String get home;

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
  /// **'字体大小'**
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
  String get readerPaper;

  /// No description provided for @readerPaperTheme.
  String get readerPaperTheme;

  /// No description provided for @readerPaperColor.
  String get readerPaperColor;

  /// No description provided for @readerPaperBuiltin.
  String get readerPaperBuiltin;

  /// No description provided for @readerPaperImage.
  String get readerPaperImage;

  /// No description provided for @readerPaperPickImage.
  String get readerPaperPickImage;

  /// No description provided for @readerPaperFitCrop.
  String get readerPaperFitCrop;

  /// No description provided for @readerPaperFitContain.
  String get readerPaperFitContain;

  /// No description provided for @readerPaperFitStretch.
  String get readerPaperFitStretch;

  /// No description provided for @readerPaperLetterbox.
  String get readerPaperLetterbox;

  /// No description provided for @readerPaperBlur.
  String get readerPaperBlur;

  /// No description provided for @readerPaperGrayscale.
  String get readerPaperGrayscale;

  /// No description provided for @readerPaperDark.
  String get readerPaperDark;

  /// No description provided for @readerPaperVineYellow.
  String get readerPaperVineYellow;

  /// No description provided for @readerTextColorAuto.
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

  /// No description provided for @readerShowChapterActions.
  ///
  /// In zh, this message translates to:
  /// **'阅读页悬浮按钮'**
  String get readerSettings;

  /// No description provided for @settingsHideR17.
  ///
  /// In zh, this message translates to:
  /// **'屏蔽 R17 作品'**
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
  /// **'简介链接用应用内打开'**
  String get novelBriefLinkInApp;

  /// No description provided for @novelBriefLinkInAppHint.
  ///
  /// In zh, this message translates to:
  /// **'关闭时用系统浏览器打开简介里的链接'**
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
  /// **'显示可拖动的点赞 / 分享 / 打赏按钮'**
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
  /// **'阅读历史'**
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

  /// No description provided for @reward.
  ///
  /// In zh, this message translates to:
  /// **'打赏'**
  String get authExpiredTitle;
  String get authExpiredHint;
  String get authExpiredRelogin;

  String get cacheClean;
  String get readerPageTurn;
  String get readerPageTurnNone;
  String get readerPageTurnCover;
  String get readerPageTurnCoverFade;
  String get readerPageTurnCurl;

  /// No description provided for @readerPageTurnPeel.
  ///
  /// In zh, this message translates to:
  /// **'仿真'**
  String get readerPageTurnPeel;
  String get readerPageTurnTranslate;
  String get cacheCleared;
  String get clear;

  String get backupTitle;

  /// No description provided for @backupExport.
  String get backupExport;

  /// No description provided for @backupExportHint.
  String get backupExportHint;

  /// No description provided for @backupImport.
  String get backupImport;

  /// No description provided for @backupImportHint.
  String get backupImportHint;

  /// No description provided for @backupShareAccount.
  String get backupShareAccount;

  /// No description provided for @backupShareAccountHint.
  String get backupShareAccountHint;

  /// No description provided for @backupPassword.
  String get backupPassword;

  /// No description provided for @backupPasswordHint.
  String get backupPasswordHint;

  /// No description provided for @backupContentHint.
  String get backupContentHint;

  /// No description provided for @backupActivated.
  String get backupActivated;

  /// No description provided for @backupImported.
  String backupImported(int count);

  /// No description provided for @backupNoAccount.
  String get backupNoAccount;

  /// No description provided for @backupFailed.
  String get backupFailed;

  /// No description provided for @backupSaveFile.
  String get backupSaveFile;

  /// No description provided for @backupPickFile.
  String get backupPickFile;

  /// No description provided for @backupSaved.
  String get backupSaved;

  /// No description provided for @backupNotice.
  String get backupNotice;

  /// No description provided for @probeCommentEditor.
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
  /// **'网络图片'**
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
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
    // Lookup logic when language+script+country codes are specified.
  switch (locale.toString()) {
    case 'zh_Hant_HK': return AppLocalizationsZhHantHk();
        case 'zh_Hant_TW': return AppLocalizationsZhHantTw();
  }


  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en': return AppLocalizationsEn();
    case 'zh': return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.'
  );
}

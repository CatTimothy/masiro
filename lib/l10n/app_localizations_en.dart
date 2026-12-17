// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get home => 'Home';

  @override
  String get favorites => 'Favorites';

  @override
  String get settings => 'Settings';

  @override
  String get more => 'More';

  @override
  String get showWindow => 'Show window';

  @override
  String get hideWindow => 'Hide window';

  @override
  String get exit => 'Exit';

  @override
  String get login => 'Log in';

  @override
  String get mobilePhoneLoginTip => 'Log in on the web page, then tap the button in the top-right corner to close it';

  @override
  String get desktopLoginTip => 'Tapping the button below opens your local Chrome or Chromium. Sign in there manually; the app detects success and closes the browser automatically';

  @override
  String get chromePath => 'Chrome or Chromium location:';

  @override
  String get chromeNotFound => 'Chrome or Chromium not found';

  @override
  String get author => 'Author';

  @override
  String get translator => 'Translator';

  @override
  String get status => 'Status';

  @override
  String get originalBook => 'Original';

  @override
  String get lastUpdated => 'Last updated';

  @override
  String get brief => 'Synopsis';

  @override
  String get errorTip => 'Something went wrong';

  @override
  String get errorNetwork => 'Network error. Check your connection and try again';

  @override
  String get errorTimeout => 'Request timed out. Try again later';

  @override
  String get errorUnauthorized => 'Session expired. Please log in again';

  @override
  String get errorForbidden => 'No permission';

  @override
  String get errorNotFound => 'Content not found or removed';

  @override
  String get errorServer => 'Server error. Try again later';

  @override
  String get errorParse => 'Failed to parse the page; the site may have changed';

  @override
  String get errorUnknown => 'Unexpected error. Try again later';

  @override
  String get previousPage => 'Previous';

  @override
  String get nextPage => 'Next';

  @override
  String get menu => 'Menu';

  @override
  String get detail => 'Details';

  @override
  String get noContentMessage => '- Nothing here -';

  @override
  String get noMoreContentTip => 'That\'s all';

  @override
  String levelLimitMessage(Object level) {
    return 'Requires level $level or above';
  }

  @override
  String levelLimitAndCostMessage(Object cost, Object level) {
    return 'Requires level $level or above and costs ${cost}G';
  }

  @override
  String get easyRefreshDragText => 'Pull to refresh';

  @override
  String get easyRefreshArmedText => 'Release to refresh';

  @override
  String get easyRefreshReadyText => 'Refreshing...';

  @override
  String get easyRefreshProcessingText => 'Refreshing...';

  @override
  String get easyRefreshProcessedText => 'Refreshed';

  @override
  String get easyRefreshNoMoreText => 'No more';

  @override
  String get easyRefreshFailedText => 'Refresh failed';

  @override
  String get easyRefreshMessageText => 'Last refreshed: %T';

  @override
  String get easyRefreshFooterDragText => 'Pull up to load more';

  @override
  String get easyRefreshFooterArmedText => 'Release to load more';

  @override
  String get easyRefreshFooterReadyText => 'Loading...';

  @override
  String get easyRefreshFooterProcessingText => 'Loading...';

  @override
  String get easyRefreshFooterProcessedText => 'Loaded';

  @override
  String get easyRefreshFooterNoMoreText => 'No more';

  @override
  String get easyRefreshFooterFailedText => 'Load failed';

  @override
  String get easyRefreshFooterMessageText => 'Last loaded: %T';

  @override
  String get startReading => 'Start reading';

  @override
  String costMessage(Object cost) {
    return 'Buying this chapter costs ${cost}G';
  }

  @override
  String get pay => 'Pay';

  @override
  String get isPaying => 'Paying...';

  @override
  String get coin => 'Coins';

  @override
  String get fan => 'Fans';

  @override
  String get id => 'ID';

  @override
  String get signIn => 'Check in';

  @override
  String get hasSignedIn => 'Checked in today';

  @override
  String get license => 'Open-source licenses';

  @override
  String get close => 'Close';

  @override
  String get cancel => 'Cancel';

  @override
  String get confirm => 'Confirm';

  @override
  String get themeMode => 'Theme mode';

  @override
  String get lightMode => 'Light';

  @override
  String get dartMode => 'Dark';

  @override
  String get systemMode => 'Follow system';

  @override
  String get themeColor => 'Theme color';

  @override
  String get primaryColor => 'Palette';

  @override
  String get wheelColor => 'Custom';

  @override
  String get reset => 'Reset';

  @override
  String get collapse => 'Collapse';

  @override
  String get expand => 'Expand';

  @override
  String get logout => 'Log out';

  @override
  String get logoutPrompt => 'Local data will be cleared, including login state and reading history. Log out?';

  @override
  String get about => 'About';

  @override
  String get currentVersion => 'Current version';

  @override
  String get projectHomepage => 'Project';

  @override
  String get websiteHomepage => 'Website';

  @override
  String get copied => 'Copied';

  @override
  String get fontSize => 'Font size';

  @override
  String get switchAccounts => 'Switch account';

  @override
  String get deleteAccount => 'Delete account';

  @override
  String get readerPaper => 'Paper';

  @override
  String get readerPaperTheme => 'Theme';

  @override
  String get readerPaperColor => 'Solid color';

  @override
  String get readerPaperBuiltin => 'Built-in paper';

  @override
  String get readerPaperImage => 'Custom image';

  @override
  String get readerPaperPickImage => 'Choose image';

  @override
  String get readerPaperFitCrop => 'Crop to fill';

  @override
  String get readerPaperFitContain => 'Fit whole image';

  @override
  String get readerPaperFitStretch => 'Stretch to fill';

  @override
  String get readerPaperLetterbox => 'Letterbox color';

  @override
  String get readerPaperBlur => 'Image blur';

  @override
  String get readerPaperGrayscale => 'Grayscale';

  @override
  String get readerPaperDark => 'Dark paper';

  @override
  String get readerPaperVineYellow => 'Vine yellow parchment';

  @override
  String get readerTextColorAuto => 'Text color follows paper';

  @override
  String get readerDirection => 'Reading direction';

  @override
  String get readerDirectionVertical => 'Vertical scroll';

  @override
  String get readerDirectionLtr => 'Horizontal (left to right)';

  @override
  String get readerDirectionRtl => 'Horizontal (right to left)';

  @override
  String get readerDirectionPerNovel => 'Apply to this novel only';

  @override
  String get readerDirectionPerNovelHint => 'Other novels keep using the global setting';

  @override
  String get autoNextChapter => 'Continuous chapters';

  @override
  String get autoNextChapterHint => 'Flip past the end of a chapter to open the next one';

  @override
  String get noPreviousChapter => 'This is the first chapter';

  @override
  String get noNextChapter => 'This is the last chapter';

  @override
  String get readerMarginHorizontal => 'Horizontal margin';

  @override
  String get volumeKeysPageTurn => 'Volume key paging';

  @override
  String get volumeKeysPageTurnHint =>
      'Use volume keys to turn pages while reading';

  @override
  String get readerShowOriginalBlank => 'Show original blank lines';

  @override
  String get readerShowOriginalBlankHint =>
      'Keep the blank lines between paragraphs from the original '
      '(hidden by default)';

  @override
  String get readerFirstLineIndent => 'First-line indent';

  @override
  String get readerFirstLineIndentHint =>
      'Indent the first line of paragraphs; paragraphs that already start '
      'with spaces are kept as-is';

  @override
  String get readerSettings => 'Reading settings';

  @override
  String get zhVariant => 'Chinese variant';

  @override
  String get zhVariantHint =>
      'Only readable content (titles, chapters, brief) is converted; '
      'UI text is unchanged';

  @override
  String get zhVariantNone => 'No conversion';

  @override
  String get zhVariantSimplified => 'Convert all to Simplified';

  @override
  String get zhVariantTraditional => 'Convert all to Traditional';

  @override
  String get novelBriefLinkInApp => 'Open links in app';

  @override
  String get novelBriefLinkInAppHint =>
      'When off, links in the synopsis and reader open in the system browser';

  @override
  String get settingsHideR17 => 'Hide R17 works';

  @override
  String get settingsHideR17Hint => 'Hide novels tagged R17 from lists';

  @override
  String get readerShowChapterActions => 'Floating reader actions';

  @override
  String get readerShowChapterActionsHint =>
      'Show like / share / reward above the bottom bar when it is shown';

  @override
  String get readerAllowTextSelection => 'Long-press to copy';

  @override
  String get readerAllowTextSelectionHint =>
      'Long-press the text to select and copy';

  @override
  String get readerMarginVertical => 'Vertical margin';

  @override
  String get addAnAccount => 'Add account';

  @override
  String get novelComments => 'Novel comments';

  @override
  String get chapterComments => 'Chapter comments';

  @override
  String get reply => 'Reply';

  @override
  String viewMoreReplies(Object count) {
    return 'View more replies ($count)';
  }

  @override
  String get jumpTo => 'Jump to';

  @override
  String get theme => 'Theme';

  @override
  String get logs => 'Logs';

  @override
  String get copyLogs => 'Copy logs';

  @override
  String get clearLogs => 'Clear logs';

  @override
  String get logsCleared => 'Logs cleared';

  @override
  String get noLogs => 'No logs yet';

  @override
  String get logsCurrentRun => 'This run';

  @override
  String get logsHistory => 'History';

  @override
  String logsSelectedCount(Object count) {
    return '$count selected';
  }

  @override
  String get selectAllLogs => 'Select all';

  @override
  String get deleteLogs => 'Delete';

  @override
  String deleteLogsConfirm(Object count) {
    return 'Delete logs of $count day(s)?';
  }

  @override
  String get shareLogs => 'Share';

  @override
  String get exportLogs => 'Export';

  @override
  String get clearAllLogs => 'Clear all logs';

  @override
  String get clearAllLogsConfirm => 'History and this run\'s logs will be deleted permanently. Continue?';

  @override
  String get noHistoryLogs => 'No history logs';

  @override
  String get logsDeleted => 'Selected logs deleted';

  @override
  String get logFileSubject => 'Masiro logs';

  @override
  String get logSaved => 'Logs saved';

  @override
  String get searchHint => 'Search novels';

  @override
  String get initialPage => 'Start page';

  @override
  String get initialPageHint => 'Saved. Takes effect next launch';

  @override
  String get hexColor => 'Color code';

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'Follow system';

  @override
  String get languageZh => '简体中文';

  @override
  String get languageZhHant => '繁體中文';

  @override
  String get languageEn => 'English';

  @override
  String get filterOptions => 'Filters';

  @override
  String get filterAll => 'All';

  @override
  String get translatedWork => 'Translated';

  @override
  String get sortBy => 'Sort by';

  @override
  String get tagFilter => 'Tags';

  @override
  String get dumpFilterForm => 'Dump filter form (debug)';

  @override
  String get dumpRecentUpdates => 'Dump recent updates (debug)';

  @override
  String dumpFilterFormDone(Object count) {
    return 'Dumped $count items, see logs';
  }

  @override
  String get dumpHomeSections => 'Dump home sections (debug)';

  @override
  String get announcement => 'Announcements';

  @override
  String get novelRecommendation => 'Recommendations';

  @override
  String get searchHistory => 'Search history';

  @override
  String get clearAll => 'Clear all';

  @override
  String get seeMore => 'See more';

  @override
  String get forumRecommendation => 'Forum picks';

  @override
  String get dumpCollectProbe => 'Dump collect/random endpoints (debug)';

  @override
  String get dumpProbe => 'Safe endpoint probe (debug)';

  @override
  String get randomRecommendation => 'Random';

  @override
  String get refresh => 'Refresh';

  @override
  String get dumpCollectForm => 'Dump collect form (debug)';

  @override
  String get operationFailed => 'Action failed, please retry';

  @override
  String get homeRefreshInterval => 'Home refresh interval';

  @override
  String get never => 'Never';

  @override
  String get immediately => 'Every time';

  @override
  String everyMinutes(Object minutes) {
    return 'Every $minutes min';
  }

  @override
  String get saved => 'Saved';

  @override
  String get refreshed => 'Refreshed';

  @override
  String get rememberHomeTab => 'Remember home tab';

  @override
  String get rememberHomeTabHint => 'Stay on the last sub-tab when returning';

  @override
  String get continueReading => 'Last read';

  @override
  String autoSignInDone(Object count) {
    return 'Signed in $count accounts';
  }

  @override
  String get alreadySignedIn => 'Already checked in today';

  @override
  String get signInNothingToDo => 'No account to sign in';

  @override
  String get history => 'Reading history';

  @override
  String get clearHistory => 'Clear history';

  @override
  String get autoSignIn => 'Auto sign-in';

  @override
  String get autoSignInDescription => 'Sign in all logged-in accounts once per day';

  @override
  String get checkUpdate => 'Check for updates';

  @override
  String get autoCheckUpdate => 'Auto check for updates';

  @override
  String get updateAvailable => 'Update available';

  @override
  String get newVersion => 'New version';

  @override
  String get download => 'Download';

  @override
  String get latestVersion => 'You are on the latest version';

  @override
  String get noReleaseYet => 'No release published yet';

  @override
  String get doubleBackToExit => 'Double back to exit';

  @override
  String get doubleBackToExitDescription => 'Press back twice quickly to exit the app';

  @override
  String get pressAgainToExit => 'Press back again to exit';

  @override
  String get restoreHomeTabOnLaunch => 'Restore last tab on launch';

  @override
  String get authExpiredTitle => 'Session expired';

  @override
  String get authExpiredHint => 'Your sign-in has expired. Please sign in again to continue.';

  @override
  String get authExpiredRelogin => 'Sign in';

  @override
  String get readerPageTurn => 'Page turn animation';

  @override
  String get readerPageTurnNone => 'Default';

  @override
  @override
  String get readerPageTurnCoverFade => 'Cover (transparent)';

  @override
  String get readerPageTurnCover => 'Cover';

  @override
  String get readerPageTurnCurl => 'Depth';

  @override
  String get readerPageTurnPeel => 'Page curl';

  @override
  String get readerPageTurnTranslate => 'Slide';

  @override
  String get cacheClean => 'Clear cache';

  @override
  String get cacheCleared => 'Cache cleared';

  @override
  String get clear => 'Clear';

  @override
  String get backupTitle => 'Backup & restore';

  @override
  String get backupExport => 'Export backup';

  @override
  String get backupExportHint =>
      'Export all accounts and settings as an encrypted token';

  @override
  String get backupImport => 'Import backup';

  @override
  String get backupImportHint => 'Choose a backup file (.zip) and enter the password';

  @override
  String get backupShareAccount => 'Share current account';

  @override
  String get backupShareAccountHint =>
      'Export only the signed-in account (encrypted)';

  @override
  String get backupPassword => 'Set password';

  @override
  String get backupPasswordHint => 'Backup password (min 4 chars)';

  @override
  String get backupContentHint => 'Paste backup content';

  @override
  String get backupActivated => 'Backup restored, account is ready';

  @override
  String backupImported(int count) => 'Restored $count accounts';

  @override
  String get backupNoAccount => 'No signed-in account';

  @override
  String get backupFailed => 'Backup operation failed';

  @override
  String get backupSaveFile => 'Save as file';

  @override
  String get backupPickFile => 'Pick backup file';

  @override
  String get backupSaved => 'Backup saved';

  @override
  String get backupNotice =>
      'The backup contains account cookies. Keep it safe; restart the app '
      'after importing.';

  @override
  String get probeCommentEditor => 'Probe comment editor (emoji/@/image)';

  @override
  String get comment => 'Comment';

  @override
  String get commentBold => 'Bold';

  @override
  String get commentStrike => 'Strikethrough';

  @override
  String get commentQuote => 'Quote';

  @override
  String get commentLink => 'Link';

  @override
  String get commentLinkText => 'Link text';

  @override
  String get commentLinkInsert => 'Insert';

  @override
  String get commentEmoji => 'Emoji';

  @override
  String get commentMention => '@User';

  @override
  String get commentPreview => 'Preview';

  @override
  String get commentImage => 'Image URL';

  @override
  String get commentImageHint => 'Image link';

  @override
  String get commentImageByUrl => 'Image URL';

  @override
  String get commentImageUpload => 'Upload image';

  @override
  String get commentImageUploadHint => '5G per image';

  @override
  String get commentImageUploadFailed => 'Image upload failed';

  @override
  String get commentMentionHint => 'Search user name';

  @override
  String get commentMentionEmpty => 'No user found';

  @override
  String get commentDelete => 'Delete comment';

  @override
  String get commentDeleted => 'Deleted';

  @override
  String get commentDeleteFailed => 'Delete failed, please retry';

  @override
  String get commentReport => 'Report';

  @override
  String get commentReportReason => 'Report reason';

  @override
  String get commentReportEmpty => 'Reason cannot be empty';

  @override
  String get commentReported => 'Reported';

  @override
  String get commentReportFailed => 'Report failed, please retry';

  @override
  String get send => 'Send';

  @override
  String get commentInputHint => 'Say something…';

  @override
  String get commentEmpty => 'Comment cannot be empty';

  @override
  String get commentFailed => 'Comment failed, please retry';

  @override
  String get commentPosted => 'Comment posted';

  @override
  String get reward => 'Reward';

  @override
  String get rewardTaxTitle => 'Tax rate:';

  @override
  String get rewardTaxPrincipal => 'Principal (G)';

  @override
  String get rewardTaxAmount => 'Tax (G)';

  @override
  String get rewardAmountHint => 'Amount';

  @override
  String get rewardFailed => 'Reward failed, check your login or network';

  @override
  String get restoreHomeTabOnLaunchHint => 'When off, the app always starts on the first tab';
}

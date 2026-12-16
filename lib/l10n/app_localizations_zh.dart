// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get home => '首页';

  @override
  String get favorites => '收藏';

  @override
  String get settings => '设置';

  @override
  String get more => '更多';

  @override
  String get showWindow => '显示窗口';

  @override
  String get hideWindow => '隐藏窗口';

  @override
  String get exit => '退出';

  @override
  String get login => '登录';

  @override
  String get mobilePhoneLoginTip => '请在网页中登录，登录成功后点击右上角按钮关闭当前页面';

  @override
  String get desktopLoginTip => '点击下面按钮将打开本地安装的 Chrome 或 Chromium 浏览器，请手动输入帐号密码进行登录，本软件在检测到登录成功后会自动关闭浏览器';

  @override
  String get chromePath => 'Chrome 或 Chromium 安装位置:';

  @override
  String get chromeNotFound => '未检测到 Chrome 或 Chromium 浏览器';

  @override
  String get author => '作者';

  @override
  String get translator => '翻译';

  @override
  String get status => '状态';

  @override
  String get originalBook => '原创';

  @override
  String get lastUpdated => '最近更新';

  @override
  String get brief => '简介';

  @override
  String get errorTip => '出错啦~';

  @override
  String get errorNetwork => '网络连接失败，请检查网络后重试';

  @override
  String get errorTimeout => '请求超时，请稍后重试';

  @override
  String get errorUnauthorized => '登录状态已失效，请重新登录';

  @override
  String get errorForbidden => '没有访问权限';

  @override
  String get errorNotFound => '内容不存在或已被删除';

  @override
  String get errorServer => '服务器出错了，请稍后重试';

  @override
  String get errorParse => '页面解析失败，站点可能已改版';

  @override
  String get errorUnknown => '发生未知错误，请稍后重试';

  @override
  String get previousPage => '上一页';

  @override
  String get nextPage => '下一页';

  @override
  String get menu => '菜单';

  @override
  String get detail => '详情';

  @override
  String get noContentMessage => '- 空空如也 -';

  @override
  String get noMoreContentTip => '没有更多啦~';

  @override
  String levelLimitMessage(Object level) {
    return '等级 $level 以上用户才能访问';
  }

  @override
  String levelLimitAndCostMessage(Object cost, Object level) {
    return '等级 $level 以上用户才能访问，将消耗 ${cost}G';
  }

  @override
  String get easyRefreshDragText => '下拉刷新';

  @override
  String get easyRefreshArmedText => '松开刷新';

  @override
  String get easyRefreshReadyText => '刷新中...';

  @override
  String get easyRefreshProcessingText => '刷新中...';

  @override
  String get easyRefreshProcessedText => '刷新成功';

  @override
  String get easyRefreshNoMoreText => '没有更多了';

  @override
  String get easyRefreshFailedText => '刷新失败';

  @override
  String get easyRefreshMessageText => '上次刷新时间: %T';

  @override
  String get easyRefreshFooterDragText => '上拉加载更多';

  @override
  String get easyRefreshFooterArmedText => '松开加载更多';

  @override
  String get easyRefreshFooterReadyText => '加载中...';

  @override
  String get easyRefreshFooterProcessingText => '加载中...';

  @override
  String get easyRefreshFooterProcessedText => '加载成功';

  @override
  String get easyRefreshFooterNoMoreText => '没有更多了';

  @override
  String get easyRefreshFooterFailedText => '加载失败';

  @override
  String get easyRefreshFooterMessageText => '上次加载时间: %T';

  @override
  String get startReading => '开始阅读';

  @override
  String costMessage(Object cost) {
    return '购买当前章节将消耗 ${cost}G';
  }

  @override
  String get pay => '支付';

  @override
  String get isPaying => '支付中...';

  @override
  String get coin => '金币';

  @override
  String get fan => '粉丝';

  @override
  String get id => 'ID';

  @override
  String get signIn => '签到';

  @override
  String get hasSignedIn => '今日已打卡';

  @override
  String get license => '开源协议';

  @override
  String get close => '关闭';

  @override
  String get cancel => '取消';

  @override
  String get confirm => '确认';

  @override
  String get themeMode => '主题模式';

  @override
  String get lightMode => '日间模式';

  @override
  String get dartMode => '夜间模式';

  @override
  String get systemMode => '跟随系统';

  @override
  String get themeColor => '主题颜色';

  @override
  String get primaryColor => '主色调';

  @override
  String get wheelColor => '自定义';

  @override
  String get reset => '重置';

  @override
  String get collapse => '折叠';

  @override
  String get expand => '展开';

  @override
  String get logout => '登出';

  @override
  String get logoutPrompt => '将清除本地存储的数据，包括但不限于登录信息和历史记录，确定要退出登录吗?';

  @override
  String get about => '关于';

  @override
  String get currentVersion => '当前版本';

  @override
  String get projectHomepage => '项目主页';

  @override
  String get websiteHomepage => '网站主页';

  @override
  String get copied => '已复制';

  @override
  String get fontSize => '字体大小';

  @override
  String get switchAccounts => '切换账号';

  @override
  String get deleteAccount => '删除账号';

  @override
  String get readerPaper => '纸张';

  @override
  String get readerPaperTheme => '跟随主题';

  @override
  String get readerPaperColor => '纯色';

  @override
  String get readerPaperBuiltin => '内置纸张';

  @override
  String get readerPaperImage => '自定义图片';

  @override
  String get readerPaperPickImage => '选择图片';

  @override
  String get readerPaperFitCrop => '裁切铺满';

  @override
  String get readerPaperFitContain => '完整显示';

  @override
  String get readerPaperFitStretch => '拉伸铺满';

  @override
  String get readerPaperLetterbox => '留白颜色';

  @override
  String get readerPaperBlur => '图片模糊';

  @override
  String get readerPaperGrayscale => '黑白程度';

  @override
  String get readerPaperDark => '深色纸张';

  @override
  String get readerPaperVineYellow => '米黄羊皮纸';

  @override
  String get readerTextColorAuto => '文字颜色跟随纸张';

  @override
  String get readerDirection => '阅读方向';

  @override
  String get readerDirectionVertical => '上下滚动';

  @override
  String get readerDirectionLtr => '左右翻页（从左往右）';

  @override
  String get readerDirectionRtl => '左右翻页（从右往左）';

  @override
  String get readerDirectionPerNovel => '仅对本作品生效';

  @override
  String get readerDirectionPerNovelHint => '其它作品仍使用全局设置';

  @override
  String get autoNextChapter => '连续翻章';

  @override
  String get autoNextChapterHint => '读到章节末尾继续翻页时自动进入下一章';

  @override
  String get noPreviousChapter => '已经是第一章了';

  @override
  String get noNextChapter => '已经是最后一章了';

  @override
  String get readerMarginHorizontal => '左右留白';

  @override
  String get volumeKeysPageTurn => '音量键翻页';

  @override
  String get volumeKeysPageTurnHint => '阅读时按音量键翻上一页/下一页';

  @override
  String get readerShowOriginalBlank => '显示原文空白';

  @override
  String get readerShowOriginalBlankHint => '按原文显示段落之间的空行（默认隐藏）';

  @override
  String get readerFirstLineIndent => '首行缩进';

  @override
  String get readerFirstLineIndentHint => '段落首行缩进两字；原文已有空格的段落保持原样';

  @override
  String get readerSettings => '阅读设置';

  @override
  String get zhVariant => '简繁转换';

  @override
  String get zhVariantHint => '只转换可阅读的内容（标题、正文、简介等），不影响界面文字';

  @override
  String get zhVariantNone => '不转换';

  @override
  String get zhVariantSimplified => '一律转换成简体';

  @override
  String get zhVariantTraditional => '一律转换成繁体';

  @override
  String get novelBriefLinkInApp => '链接用应用内打开';

  @override
  String get novelBriefLinkInAppHint => '关闭时简介和正文里的链接用系统浏览器打开';

  @override
  String get settingsHideR17 => '屏蔽 R17 作品';

  @override
  String get settingsHideR17Hint => '列表里不显示带 R17 标签的作品';

  @override
  String get readerShowChapterActions => '阅读页悬浮按钮';

  @override
  String get readerShowChapterActionsHint => '呼出底栏时在底栏上方显示点赞 / 分享 / 打赏按钮';

  @override
  String get readerAllowTextSelection => '长按复制文字';

  @override
  String get readerAllowTextSelectionHint => '长按正文可选择并复制';

  @override
  String get readerMarginVertical => '上下留白';

  @override
  String get addAnAccount => '添加账号';

  @override
  String get novelComments => '小说评论';

  @override
  String get chapterComments => '章节评论';

  @override
  String get reply => '回复';

  @override
  String viewMoreReplies(Object count) {
    return '查看更多回复 ($count)';
  }

  @override
  String get jumpTo => '跳转到';

  @override
  String get theme => '主题';

  @override
  String get logs => '日志';

  @override
  String get copyLogs => '复制日志';

  @override
  String get clearLogs => '清空日志';

  @override
  String get logsCleared => '日志已清空';

  @override
  String get noLogs => '暂无日志';

  @override
  String get logsCurrentRun => '本次运行';

  @override
  String get logsHistory => '历史日志';

  @override
  String logsSelectedCount(Object count) {
    return '已选 $count 项';
  }

  @override
  String get selectAllLogs => '全选';

  @override
  String get deleteLogs => '删除';

  @override
  String deleteLogsConfirm(Object count) {
    return '将删除选中的 $count 天日志，确定吗？';
  }

  @override
  String get shareLogs => '分享';

  @override
  String get exportLogs => '导出';

  @override
  String get clearAllLogs => '清空所有日志';

  @override
  String get clearAllLogsConfirm => '将删除历史日志和本次运行的日志，此操作不可恢复，确定吗？';

  @override
  String get noHistoryLogs => '暂无历史日志';

  @override
  String get logsDeleted => '已删除选中的日志';

  @override
  String get logFileSubject => '真白萌日志';

  @override
  String get logSaved => '日志已保存';

  @override
  String get searchHint => '搜索小说';

  @override
  String get initialPage => '初始页面';

  @override
  String get initialPageHint => '已保存，下次启动生效';

  @override
  String get hexColor => '颜色代码';

  @override
  String get language => '语言';

  @override
  String get languageSystem => '跟随系统';

  @override
  String get languageZh => '简体中文';

  @override
  String get languageZhHant => '繁體中文';

  @override
  String get languageEn => 'English';

  @override
  String get filterOptions => '筛选';

  @override
  String get filterAll => '全部';

  @override
  String get translatedWork => '翻译';

  @override
  String get sortBy => '排序';

  @override
  String get tagFilter => '标签';

  @override
  String get dumpFilterForm => '抓取筛选表单（调试）';

  @override
  String get dumpRecentUpdates => '抓取最近更新（调试）';

  @override
  String dumpFilterFormDone(Object count) {
    return '已抓取 $count 项，见日志';
  }

  @override
  String get dumpHomeSections => '抓取首页板块（调试）';

  @override
  String get announcement => '公告';

  @override
  String get novelRecommendation => '小说推荐';

  @override
  String get searchHistory => '搜索历史';

  @override
  String get clearAll => '全部清空';

  @override
  String get seeMore => '查看更多';

  @override
  String get forumRecommendation => '论坛推荐';

  @override
  String get dumpCollectProbe => '抓取收藏/随机接口（调试）';

  @override
  String get dumpProbe => '安全探测接口（调试）';

  @override
  String get randomRecommendation => '随机推荐';

  @override
  String get refresh => '刷新';

  @override
  String get dumpCollectForm => '抓取收藏按钮结构（调试）';

  @override
  String get operationFailed => '操作失败，请重试';

  @override
  String get homeRefreshInterval => '首页刷新频率';

  @override
  String get never => '不刷新';

  @override
  String get immediately => '立刻刷新';

  @override
  String everyMinutes(Object minutes) {
    return '隔$minutes分钟';
  }

  @override
  String get saved => '已保存';

  @override
  String get refreshed => '已刷新';

  @override
  String get rememberHomeTab => '记住首页子页面';

  @override
  String get rememberHomeTabHint => '切回首页时停留在上次的分页';

  @override
  String get continueReading => '上次读到';

  @override
  String autoSignInDone(Object count) {
    return '已自动签到 $count 个账号';
  }

  @override
  String get alreadySignedIn => '今日已打卡';

  @override
  String get signInNothingToDo => '没有可签到的账号';

  @override
  String get history => '阅读历史';

  @override
  String get clearHistory => '清空历史';

  @override
  String get autoSignIn => '自动签到';

  @override
  String get autoSignInDescription => '每天首次打开时替所有已登录账号签到';

  @override
  String get checkUpdate => '检查版本更新';

  @override
  String get autoCheckUpdate => '自动检查更新';

  @override
  String get updateAvailable => '发现新版本';

  @override
  String get newVersion => '新版本';

  @override
  String get download => '下载';

  @override
  String get latestVersion => '已是最新版本';

  @override
  String get noReleaseYet => '暂未发布版本';

  @override
  String get doubleBackToExit => '连按两次返回退出';

  @override
  String get doubleBackToExitDescription => '开启后需连续按两次返回键才退出 App';

  @override
  String get pressAgainToExit => '再按一次返回退出';

  @override
  String get restoreHomeTabOnLaunch => '启动时恢复上次分页';

  @override
  String get restoreHomeTabOnLaunchHint => '关闭时每次打开 App 都从「翻译」开始';

  @override
  String get authExpiredTitle => '登录已过期';

  @override
  String get authExpiredHint => '登录状态已失效，请重新登录后再继续使用。';

  @override
  String get authExpiredRelogin => '去登录';

  @override
  String get readerPageTurn => '翻页动画';

  @override
  String get readerPageTurnNone => '默认';

  @override
  @override
  String get readerPageTurnCoverFade => '覆盖（透明）';

  @override
  String get readerPageTurnCover => '覆盖';

  @override
  String get readerPageTurnCurl => '景深';

  @override
  String get readerPageTurnPeel => '仿真';

  @override
  String get readerPageTurnTranslate => '平移';

  @override
  String get cacheClean => '缓存清理';

  @override
  String get cacheCleared => '缓存已清理';

  @override
  String get clear => '清理';

  @override
  String get backupTitle => '备份与恢复';

  @override
  String get backupExport => '导出备份';

  @override
  String get backupExportHint => '把所有账号、设置、阅读进度、自定义背景图、纸张颜色与字体导出成备份文件（.zip）';

  @override
  String get backupImport => '导入备份';

  @override
  String get backupImportHint => '选择备份文件（.zip）并输入密码恢复';

  @override
  String get backupShareAccount => '分享当前账号';

  @override
  String get backupShareAccountHint => '只导出当前登录的账号（口令加密）';

  @override
  String get backupPassword => '设置密码';

  @override
  String get backupPasswordHint => '备份密码（至少 4 位）';

  @override
  String get backupContentHint => '粘贴备份内容';

  @override
  String get backupActivated => '备份已恢复，账号已就绪';

  @override
  String backupImported(int count) => '已恢复 $count 个账号';

  @override
  String get backupNoAccount => '当前没有登录的账号';

  @override
  String get backupFailed => '备份操作失败';

  @override
  String get backupSaveFile => '保存为文件';

  @override
  String get backupPickFile => '选择备份文件';

  @override
  String get backupSaved => '备份已保存';

  @override
  String get backupNotice => '备份文件是压缩包，内含账号 cookie、阅读进度、自定义背景图、纸张颜色与字体（可选），请妥善保管；导入后建议重启 App 让账号生效。';

  @override
  String get probeCommentEditor => '抓取评论编辑器（表情/@/图片）';

  @override
  String get comment => '评论';

  @override
  String get commentBold => '加粗';

  @override
  String get commentStrike => '删除线';

  @override
  String get commentQuote => '引用';

  @override
  String get commentLink => '链接';

  @override
  String get commentLinkText => '链接文字';

  @override
  String get commentLinkInsert => '插入';

  @override
  String get commentEmoji => '表情';

  @override
  String get commentMention => '@用户';

  @override
  String get commentPreview => '预览';

  @override
  String get commentImage => '网络图片';

  @override
  String get commentImageHint => '图片链接';

  @override
  String get commentImageByUrl => '网络图片（填链接）';

  @override
  String get commentImageUpload => '上传图片';

  @override
  String get commentImageUploadHint => '每张图手续费 5G';

  @override
  String get commentImageUploadFailed => '图片上传失败';

  @override
  String get commentMentionHint => '搜索用户名';

  @override
  String get commentMentionEmpty => '没有找到用户';

  @override
  String get commentDelete => '删除评论';

  @override
  String get commentDeleted => '已删除';

  @override
  String get commentDeleteFailed => '删除失败，请稍后重试';

  @override
  String get commentReport => '举报';

  @override
  String get commentReportReason => '举报理由';

  @override
  String get commentReportEmpty => '举报理由不能为空';

  @override
  String get commentReported => '举报成功';

  @override
  String get commentReportFailed => '举报失败，请稍后重试';

  @override
  String get send => '发送';

  @override
  String get commentInputHint => '说点什么…';

  @override
  String get commentEmpty => '评论内容不能为空';

  @override
  String get commentFailed => '评论失败，请稍后重试';

  @override
  String get commentPosted => '评论成功';

  @override
  String get reward => '打赏';

  @override
  String get rewardTaxTitle => '税率：';

  @override
  String get rewardTaxPrincipal => '本金 (G)';

  @override
  String get rewardTaxAmount => '税金 (G)';

  @override
  String get rewardAmountHint => '金额';

  @override
  String get rewardFailed => '打赏失败，请检查登录状态或网络';
}

/// The translations for Chinese, as used in Hong Kong, using the Han script (`zh_Hant_HK`).
class AppLocalizationsZhHantHk extends AppLocalizationsZh {
  AppLocalizationsZhHantHk(): super('zh_Hant_HK');

  @override
  String get home => '首頁';

  @override
  String get favorites => '收藏';

  @override
  String get settings => '設定';

  @override
  String get more => '更多';

  @override
  String get showWindow => '顯示視窗';

  @override
  String get hideWindow => '隱藏視窗';

  @override
  String get exit => '結束';

  @override
  String get login => '登入';

  @override
  String get mobilePhoneLoginTip => '請在網頁中登入，登入成功後點擊右上角按鈕關閉目前頁面';

  @override
  String get desktopLoginTip => '點擊下方按鈕會開啟本機安裝的 Chrome 或 Chromium，請手動輸入帳號密碼登入，本軟體偵測到登入成功後會自動關閉瀏覽器';

  @override
  String get chromePath => 'Chrome 或 Chromium 安裝位置:';

  @override
  String get chromeNotFound => '未偵測到 Chrome 或 Chromium 瀏覽器';

  @override
  String get author => '作者';

  @override
  String get translator => '翻譯';

  @override
  String get status => '狀態';

  @override
  String get originalBook => '原創';

  @override
  String get lastUpdated => '最近更新';

  @override
  String get brief => '簡介';

  @override
  String get errorTip => '出錯啦~';

  @override
  String get errorNetwork => '網路連線失敗，請檢查網路後重試';

  @override
  String get errorTimeout => '請求逾時，請稍後重試';

  @override
  String get errorUnauthorized => '登入狀態已失效，請重新登入';

  @override
  String get errorForbidden => '沒有存取權限';

  @override
  String get errorNotFound => '內容不存在或已被刪除';

  @override
  String get errorServer => '伺服器出錯了，請稍後重試';

  @override
  String get errorParse => '頁面解析失敗，站點可能已改版';

  @override
  String get errorUnknown => '發生未知錯誤，請稍後重試';

  @override
  String get previousPage => '上一頁';

  @override
  String get nextPage => '下一頁';

  @override
  String get menu => '選單';

  @override
  String get detail => '詳情';

  @override
  String get noContentMessage => '- 空空如也 -';

  @override
  String get noMoreContentTip => '沒有更多啦~';

  @override
  String levelLimitMessage(Object level) {
    return '等級 $level 以上使用者才能存取';
  }

  @override
  String levelLimitAndCostMessage(Object cost, Object level) {
    return '等級 $level 以上使用者才能存取，將消耗 ${cost}G';
  }

  @override
  String get easyRefreshDragText => '下拉重新整理';

  @override
  String get easyRefreshArmedText => '放開重新整理';

  @override
  String get easyRefreshReadyText => '重新整理中...';

  @override
  String get easyRefreshProcessingText => '重新整理中...';

  @override
  String get easyRefreshProcessedText => '重新整理成功';

  @override
  String get easyRefreshNoMoreText => '沒有更多了';

  @override
  String get easyRefreshFailedText => '重新整理失敗';

  @override
  String get easyRefreshMessageText => '上次重新整理時間: %T';

  @override
  String get easyRefreshFooterDragText => '上拉載入更多';

  @override
  String get easyRefreshFooterArmedText => '放開載入更多';

  @override
  String get easyRefreshFooterReadyText => '載入中...';

  @override
  String get easyRefreshFooterProcessingText => '載入中...';

  @override
  String get easyRefreshFooterProcessedText => '載入成功';

  @override
  String get easyRefreshFooterNoMoreText => '沒有更多了';

  @override
  String get easyRefreshFooterFailedText => '載入失敗';

  @override
  String get easyRefreshFooterMessageText => '上次載入時間: %T';

  @override
  String get startReading => '開始閱讀';

  @override
  String costMessage(Object cost) {
    return '購買目前章節將消耗 ${cost}G';
  }

  @override
  String get pay => '支付';

  @override
  String get isPaying => '支付中...';

  @override
  String get coin => '金幣';

  @override
  String get fan => '粉絲';

  @override
  String get id => 'ID';

  @override
  String get signIn => '簽到';

  @override
  String get hasSignedIn => '今日已打卡';

  @override
  String get license => '開源協議';

  @override
  String get close => '關閉';

  @override
  String get cancel => '取消';

  @override
  String get confirm => '確認';

  @override
  String get themeMode => '主題模式';

  @override
  String get lightMode => '日間模式';

  @override
  String get dartMode => '夜間模式';

  @override
  String get systemMode => '跟隨系統';

  @override
  String get themeColor => '主題顏色';

  @override
  String get primaryColor => '主色調';

  @override
  String get wheelColor => '自訂';

  @override
  String get reset => '重設';

  @override
  String get collapse => '收合';

  @override
  String get expand => '展開';

  @override
  String get logout => '登出';

  @override
  String get logoutPrompt => '將清除本機儲存的資料，包括但不限於登入資訊和歷史記錄，確定要登出嗎?';

  @override
  String get about => '關於';

  @override
  String get currentVersion => '目前版本';

  @override
  String get projectHomepage => '專案主頁';

  @override
  String get websiteHomepage => '網站主頁';

  @override
  String get copied => '已複製';

  @override
  String get fontSize => '字型大小';

  @override
  String get switchAccounts => '切換帳號';

  @override
  String get deleteAccount => '刪除帳號';

  @override
  String get readerDirection => '閱讀方向';

  @override
  String get readerDirectionVertical => '上下捲動';

  @override
  String get readerDirectionLtr => '左右翻頁（從左往右）';

  @override
  String get readerDirectionRtl => '左右翻頁（從右往左）';

  @override
  String get readerDirectionPerNovel => '僅對本作品生效';

  @override
  String get readerDirectionPerNovelHint => '其它作品仍使用全域設定';

  @override
  String get autoNextChapter => '連續翻章';

  @override
  String get autoNextChapterHint => '讀到章節末尾繼續翻頁時自動進入下一章';

  @override
  String get noPreviousChapter => '已經是第一章了';

  @override
  String get noNextChapter => '已經是最後一章了';

  @override
  String get readerMarginHorizontal => '左右留白';

  @override
  String get readerMarginVertical => '上下留白';

  @override
  String get addAnAccount => '新增帳號';

  @override
  String get novelComments => '小說評論';

  @override
  String get chapterComments => '章節評論';

  @override
  String get reply => '回覆';

  @override
  String viewMoreReplies(Object count) {
    return '查看更多回覆 ($count)';
  }

  @override
  String get jumpTo => '跳轉到';

  @override
  String get theme => '主題';

  @override
  String get logs => '日誌';

  @override
  String get copyLogs => '複製日誌';

  @override
  String get clearLogs => '清空日誌';

  @override
  String get logsCleared => '日誌已清空';

  @override
  String get noLogs => '暫無日誌';

  @override
  String get logsCurrentRun => '本次執行';

  @override
  String get logsHistory => '歷史日誌';

  @override
  String logsSelectedCount(Object count) {
    return '已選 $count 項';
  }

  @override
  String get selectAllLogs => '全選';

  @override
  String get deleteLogs => '刪除';

  @override
  String deleteLogsConfirm(Object count) {
    return '將刪除選中的 $count 天日誌，確定嗎?';
  }

  @override
  String get shareLogs => '分享';

  @override
  String get exportLogs => '匯出';

  @override
  String get clearAllLogs => '清空所有日誌';

  @override
  String get clearAllLogsConfirm => '將刪除歷史日誌和本次執行的日誌，此操作不可復原，確定嗎?';

  @override
  String get noHistoryLogs => '暫無歷史日誌';

  @override
  String get logsDeleted => '已刪除選中的日誌';

  @override
  String get logFileSubject => '真白萌日誌';

  @override
  String get logSaved => '日誌已儲存';

  @override
  String get searchHint => '搜尋小說';

  @override
  String get initialPage => '初始頁面';

  @override
  String get initialPageHint => '已儲存，下次啟動生效';

  @override
  String get hexColor => '顏色代碼';

  @override
  String get language => '語言';

  @override
  String get languageSystem => '跟隨系統';

  @override
  String get languageZh => '简体中文';

  @override
  String get languageZhHant => '繁體中文';

  @override
  String get languageEn => 'English';

  @override
  String get filterOptions => '篩選';

  @override
  String get filterAll => '全部';

  @override
  String get translatedWork => '翻譯';

  @override
  String get sortBy => '排序';

  @override
  String get tagFilter => '標籤';

  @override
  String get dumpFilterForm => '抓取篩選表單（除錯）';

  @override
  String get dumpRecentUpdates => '抓取最近更新（除錯）';

  @override
  String dumpFilterFormDone(Object count) {
    return '已抓取 $count 項，見日誌';
  }

  @override
  String get dumpHomeSections => '抓取首頁板塊（除錯）';

  @override
  String get announcement => '公告';

  @override
  String get novelRecommendation => '小說推薦';

  @override
  String get searchHistory => '搜尋歷史';

  @override
  String get clearAll => '全部清空';

  @override
  String get seeMore => '查看更多';

  @override
  String get forumRecommendation => '論壇推薦';

  @override
  String get dumpCollectProbe => '抓取收藏/隨機介面（除錯）';

  @override
  String get dumpProbe => '安全探測介面（除錯）';

  @override
  String get randomRecommendation => '隨機推薦';

  @override
  String get refresh => '刷新';

  @override
  String get dumpCollectForm => '抓取收藏按鈕結構（除錯）';

  @override
  String get operationFailed => '操作失敗，請重試';

  @override
  String get homeRefreshInterval => '首頁刷新頻率';

  @override
  String get never => '不重新整理';

  @override
  String get immediately => '立即重新整理';

  @override
  String everyMinutes(Object minutes) {
    return '隔$minutes分鐘';
  }

  @override
  String get saved => '已儲存';

  @override
  String get refreshed => '已重新整理';

  @override
  String get rememberHomeTab => '記住首頁子頁面';

  @override
  String get rememberHomeTabHint => '切回首頁時停留在上次的分頁';

  @override
  String get continueReading => '上次讀到';

  @override
  String autoSignInDone(Object count) {
    return '已自動簽到 $count 個帳號';
  }

  @override
  String get alreadySignedIn => '今日已打卡';

  @override
  String get signInNothingToDo => '沒有可簽到的帳號';

  @override
  String get history => '閱讀歷史';

  @override
  String get clearHistory => '清空歷史';

  @override
  String get autoSignIn => '自動簽到';

  @override
  String get autoSignInDescription => '每天首次開啟時替所有已登入帳號簽到';

  @override
  String get checkUpdate => '檢查版本更新';

  @override
  String get autoCheckUpdate => '自動檢查更新';

  @override
  String get updateAvailable => '發現新版本';

  @override
  String get newVersion => '新版本';

  @override
  String get download => '下載';

  @override
  String get latestVersion => '已是最新版本';

  @override
  String get noReleaseYet => '暫未發布版本';

  @override
  String get doubleBackToExit => '連按兩次返回退出';

  @override
  String get doubleBackToExitDescription => '開啟後需連續按兩次返回鍵才退出 App';

  @override
  String get pressAgainToExit => '再按一次返回退出';

  @override
  String get restoreHomeTabOnLaunch => '啟動時恢復上次分頁';

  @override
  String get restoreHomeTabOnLaunchHint => '關閉時每次開啟 App 都從「翻譯」開始';
}

/// The translations for Chinese, as used in Taiwan, using the Han script (`zh_Hant_TW`).
class AppLocalizationsZhHantTw extends AppLocalizationsZh {
  AppLocalizationsZhHantTw(): super('zh_Hant_TW');

  @override
  String get home => '首頁';

  @override
  String get favorites => '收藏';

  @override
  String get settings => '設定';

  @override
  String get more => '更多';

  @override
  String get showWindow => '顯示視窗';

  @override
  String get hideWindow => '隱藏視窗';

  @override
  String get exit => '結束';

  @override
  String get login => '登入';

  @override
  String get mobilePhoneLoginTip => '請在網頁中登入，登入成功後點擊右上角按鈕關閉目前頁面';

  @override
  String get desktopLoginTip => '點擊下方按鈕會開啟本機安裝的 Chrome 或 Chromium，請手動輸入帳號密碼登入，本軟體偵測到登入成功後會自動關閉瀏覽器';

  @override
  String get chromePath => 'Chrome 或 Chromium 安裝位置:';

  @override
  String get chromeNotFound => '未偵測到 Chrome 或 Chromium 瀏覽器';

  @override
  String get author => '作者';

  @override
  String get translator => '翻譯';

  @override
  String get status => '狀態';

  @override
  String get originalBook => '原創';

  @override
  String get lastUpdated => '最近更新';

  @override
  String get brief => '簡介';

  @override
  String get errorTip => '出錯啦~';

  @override
  String get errorNetwork => '網路連線失敗，請檢查網路後重試';

  @override
  String get errorTimeout => '請求逾時，請稍後重試';

  @override
  String get errorUnauthorized => '登入狀態已失效，請重新登入';

  @override
  String get errorForbidden => '沒有存取權限';

  @override
  String get errorNotFound => '內容不存在或已被刪除';

  @override
  String get errorServer => '伺服器出錯了，請稍後重試';

  @override
  String get errorParse => '頁面解析失敗，站點可能已改版';

  @override
  String get errorUnknown => '發生未知錯誤，請稍後重試';

  @override
  String get previousPage => '上一頁';

  @override
  String get nextPage => '下一頁';

  @override
  String get menu => '選單';

  @override
  String get detail => '詳情';

  @override
  String get noContentMessage => '- 空空如也 -';

  @override
  String get noMoreContentTip => '沒有更多啦~';

  @override
  String levelLimitMessage(Object level) {
    return '等級 $level 以上使用者才能存取';
  }

  @override
  String levelLimitAndCostMessage(Object cost, Object level) {
    return '等級 $level 以上使用者才能存取，將消耗 ${cost}G';
  }

  @override
  String get easyRefreshDragText => '下拉重新整理';

  @override
  String get easyRefreshArmedText => '放開重新整理';

  @override
  String get easyRefreshReadyText => '重新整理中...';

  @override
  String get easyRefreshProcessingText => '重新整理中...';

  @override
  String get easyRefreshProcessedText => '重新整理成功';

  @override
  String get easyRefreshNoMoreText => '沒有更多了';

  @override
  String get easyRefreshFailedText => '重新整理失敗';

  @override
  String get easyRefreshMessageText => '上次重新整理時間: %T';

  @override
  String get easyRefreshFooterDragText => '上拉載入更多';

  @override
  String get easyRefreshFooterArmedText => '放開載入更多';

  @override
  String get easyRefreshFooterReadyText => '載入中...';

  @override
  String get easyRefreshFooterProcessingText => '載入中...';

  @override
  String get easyRefreshFooterProcessedText => '載入成功';

  @override
  String get easyRefreshFooterNoMoreText => '沒有更多了';

  @override
  String get easyRefreshFooterFailedText => '載入失敗';

  @override
  String get easyRefreshFooterMessageText => '上次載入時間: %T';

  @override
  String get startReading => '開始閱讀';

  @override
  String costMessage(Object cost) {
    return '購買目前章節將消耗 ${cost}G';
  }

  @override
  String get pay => '支付';

  @override
  String get isPaying => '支付中...';

  @override
  String get coin => '金幣';

  @override
  String get fan => '粉絲';

  @override
  String get id => 'ID';

  @override
  String get signIn => '簽到';

  @override
  String get hasSignedIn => '今日已打卡';

  @override
  String get license => '開源協議';

  @override
  String get close => '關閉';

  @override
  String get cancel => '取消';

  @override
  String get confirm => '確認';

  @override
  String get themeMode => '主題模式';

  @override
  String get lightMode => '日間模式';

  @override
  String get dartMode => '夜間模式';

  @override
  String get systemMode => '跟隨系統';

  @override
  String get themeColor => '主題顏色';

  @override
  String get primaryColor => '主色調';

  @override
  String get wheelColor => '自訂';

  @override
  String get reset => '重設';

  @override
  String get collapse => '收合';

  @override
  String get expand => '展開';

  @override
  String get logout => '登出';

  @override
  String get logoutPrompt => '將清除本機儲存的資料，包括但不限於登入資訊和歷史記錄，確定要登出嗎?';

  @override
  String get about => '關於';

  @override
  String get currentVersion => '目前版本';

  @override
  String get projectHomepage => '專案主頁';

  @override
  String get websiteHomepage => '網站主頁';

  @override
  String get copied => '已複製';

  @override
  String get fontSize => '字型大小';

  @override
  String get switchAccounts => '切換帳號';

  @override
  String get deleteAccount => '刪除帳號';

  @override
  String get readerDirection => '閱讀方向';

  @override
  String get readerDirectionVertical => '上下捲動';

  @override
  String get readerDirectionLtr => '左右翻頁（從左往右）';

  @override
  String get readerDirectionRtl => '左右翻頁（從右往左）';

  @override
  String get readerDirectionPerNovel => '僅對本作品生效';

  @override
  String get readerDirectionPerNovelHint => '其它作品仍使用全域設定';

  @override
  String get autoNextChapter => '連續翻章';

  @override
  String get autoNextChapterHint => '讀到章節末尾繼續翻頁時自動進入下一章';

  @override
  String get noPreviousChapter => '已經是第一章了';

  @override
  String get noNextChapter => '已經是最後一章了';

  @override
  String get readerMarginHorizontal => '左右留白';

  @override
  String get readerMarginVertical => '上下留白';

  @override
  String get addAnAccount => '新增帳號';

  @override
  String get novelComments => '小說評論';

  @override
  String get chapterComments => '章節評論';

  @override
  String get reply => '回覆';

  @override
  String viewMoreReplies(Object count) {
    return '查看更多回覆 ($count)';
  }

  @override
  String get jumpTo => '跳轉到';

  @override
  String get theme => '主題';

  @override
  String get logs => '日誌';

  @override
  String get copyLogs => '複製日誌';

  @override
  String get clearLogs => '清空日誌';

  @override
  String get logsCleared => '日誌已清空';

  @override
  String get noLogs => '暫無日誌';

  @override
  String get logsCurrentRun => '本次執行';

  @override
  String get logsHistory => '歷史日誌';

  @override
  String logsSelectedCount(Object count) {
    return '已選 $count 項';
  }

  @override
  String get selectAllLogs => '全選';

  @override
  String get deleteLogs => '刪除';

  @override
  String deleteLogsConfirm(Object count) {
    return '將刪除選中的 $count 天日誌，確定嗎?';
  }

  @override
  String get shareLogs => '分享';

  @override
  String get exportLogs => '匯出';

  @override
  String get clearAllLogs => '清空所有日誌';

  @override
  String get clearAllLogsConfirm => '將刪除歷史日誌和本次執行的日誌，此操作不可復原，確定嗎?';

  @override
  String get noHistoryLogs => '暫無歷史日誌';

  @override
  String get logsDeleted => '已刪除選中的日誌';

  @override
  String get logFileSubject => '真白萌日誌';

  @override
  String get logSaved => '日誌已儲存';

  @override
  String get searchHint => '搜尋小說';

  @override
  String get initialPage => '初始頁面';

  @override
  String get initialPageHint => '已儲存，下次啟動生效';

  @override
  String get hexColor => '顏色代碼';

  @override
  String get language => '語言';

  @override
  String get languageSystem => '跟隨系統';

  @override
  String get languageZh => '简体中文';

  @override
  String get languageZhHant => '繁體中文';

  @override
  String get languageEn => 'English';

  @override
  String get filterOptions => '篩選';

  @override
  String get filterAll => '全部';

  @override
  String get translatedWork => '翻譯';

  @override
  String get sortBy => '排序';

  @override
  String get tagFilter => '標籤';

  @override
  String get dumpFilterForm => '抓取篩選表單（除錯）';

  @override
  String get dumpRecentUpdates => '抓取最近更新（除錯）';

  @override
  String dumpFilterFormDone(Object count) {
    return '已抓取 $count 項，見日誌';
  }

  @override
  String get dumpHomeSections => '抓取首頁板塊（除錯）';

  @override
  String get announcement => '公告';

  @override
  String get novelRecommendation => '小說推薦';

  @override
  String get searchHistory => '搜尋歷史';

  @override
  String get clearAll => '全部清空';

  @override
  String get seeMore => '查看更多';

  @override
  String get forumRecommendation => '論壇推薦';

  @override
  String get dumpCollectProbe => '抓取收藏/隨機介面（除錯）';

  @override
  String get dumpProbe => '安全探測介面（除錯）';

  @override
  String get randomRecommendation => '隨機推薦';

  @override
  String get refresh => '刷新';

  @override
  String get dumpCollectForm => '抓取收藏按鈕結構（除錯）';

  @override
  String get operationFailed => '操作失敗，請重試';

  @override
  String get homeRefreshInterval => '首頁刷新頻率';

  @override
  String get never => '不重新整理';

  @override
  String get immediately => '立即重新整理';

  @override
  String everyMinutes(Object minutes) {
    return '隔$minutes分鐘';
  }

  @override
  String get saved => '已儲存';

  @override
  String get refreshed => '已重新整理';

  @override
  String get rememberHomeTab => '記住首頁子頁面';

  @override
  String get rememberHomeTabHint => '切回首頁時停留在上次的分頁';

  @override
  String get continueReading => '上次讀到';

  @override
  String autoSignInDone(Object count) {
    return '已自動簽到 $count 個帳號';
  }

  @override
  String get alreadySignedIn => '今日已打卡';

  @override
  String get signInNothingToDo => '沒有可簽到的帳號';

  @override
  String get history => '閱讀歷史';

  @override
  String get clearHistory => '清空歷史';

  @override
  String get autoSignIn => '自動簽到';

  @override
  String get autoSignInDescription => '每天首次開啟時替所有已登入帳號簽到';

  @override
  String get checkUpdate => '檢查版本更新';

  @override
  String get autoCheckUpdate => '自動檢查更新';

  @override
  String get updateAvailable => '發現新版本';

  @override
  String get newVersion => '新版本';

  @override
  String get download => '下載';

  @override
  String get latestVersion => '已是最新版本';

  @override
  String get noReleaseYet => '暫未發布版本';

  @override
  String get doubleBackToExit => '連按兩次返回退出';

  @override
  String get doubleBackToExitDescription => '開啟後需連續按兩次返回鍵才退出 App';

  @override
  String get pressAgainToExit => '再按一次返回退出';

  @override
  String get restoreHomeTabOnLaunch => '啟動時恢復上次分頁';

  @override
  String get restoreHomeTabOnLaunchHint => '關閉時每次開啟 App 都從「翻譯」開始';
}

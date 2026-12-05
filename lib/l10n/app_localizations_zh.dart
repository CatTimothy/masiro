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
  String get desktopLoginTip =>
      '点击下面按钮将打开本地安装的 Chrome 或 Chromium 浏览器，请手动输入帐号密码进行登录，本软件在检测到登录成功后会自动关闭浏览器';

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
  String get originalBook => '原作';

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
  String get hasSignedIn => '已签到';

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
  @override
  String get deleteAccount => '删除账号';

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
  String get translatedWork => '译作';

  @override
  String get dumpFilterForm => '抓取筛选表单（调试）';

  @override
  String dumpFilterFormDone(Object count) {
    return '已抓取 $count 个字段，见日志';
  }
}

/// The translations for Chinese, as used in Hong Kong, using the Han script (`zh_Hant_HK`).
class AppLocalizationsZhHantHk extends AppLocalizationsZh {
  AppLocalizationsZhHantHk() : super('zh_Hant_HK');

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
  String get desktopLoginTip =>
      '點擊下方按鈕會開啟本機安裝的 Chrome 或 Chromium，請手動輸入帳號密碼登入，本軟體偵測到登入成功後會自動關閉瀏覽器';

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
  String get originalBook => '原作';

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
  String get hasSignedIn => '已簽到';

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
  String get translatedWork => '譯作';

  @override
  String get dumpFilterForm => '抓取篩選表單（除錯）';

  @override
  String dumpFilterFormDone(Object count) {
    return '已抓取 $count 個欄位，見日誌';
  }
}

/// The translations for Chinese, as used in Taiwan, using the Han script (`zh_Hant_TW`).
class AppLocalizationsZhHantTw extends AppLocalizationsZh {
  AppLocalizationsZhHantTw() : super('zh_Hant_TW');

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
  String get desktopLoginTip =>
      '點擊下方按鈕會開啟本機安裝的 Chrome 或 Chromium，請手動輸入帳號密碼登入，本軟體偵測到登入成功後會自動關閉瀏覽器';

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
  String get originalBook => '原作';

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
  String get hasSignedIn => '已簽到';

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
  String get translatedWork => '譯作';

  @override
  String get dumpFilterForm => '抓取篩選表單（除錯）';

  @override
  String dumpFilterFormDone(Object count) {
    return '已抓取 $count 個欄位，見日誌';
  }
}

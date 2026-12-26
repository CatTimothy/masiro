import 'dart:io';

/// HarmonyOS NEXT：OHOS Flutter 的 dart:io 把系统名报成 `ohos`。
/// 用来在选择本地存储实现、跳过 Isar 等场景做分支。
bool get isOhos => Platform.operatingSystem == 'ohos';

bool get isAndroid => Platform.isAndroid;
bool get isIOS => Platform.isIOS;

bool isDesktop = Platform.isMacOS || Platform.isLinux || Platform.isWindows;

/// `webview_flutter` 没有 Linux / Windows 实现，这些平台不能打开应用内网页。
bool get supportsInAppWebView => !Platform.isLinux && !Platform.isWindows;

/// 鸿蒙按手机处理：需要底部导航、移动端登录页与移动端交互。
bool isMobilePhone = Platform.isAndroid || Platform.isIOS || isOhos;

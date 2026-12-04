import 'dart:io';

bool isDesktop = Platform.isMacOS || Platform.isLinux || Platform.isWindows;
bool isMobilePhone = Platform.isAndroid || Platform.isIOS;

/// HarmonyOS NEXT：OHOS Flutter 的 dart:io 把系统名报成 `ohos`。
/// 用来在选择本地存储实现、跳过 Isar 等场景做分支。
bool get isOhos => Platform.operatingSystem == 'ohos';

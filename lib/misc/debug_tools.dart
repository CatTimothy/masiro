import 'package:flutter/foundation.dart';

/// 是否显示调试工具（日志页里的「抓取筛选表单」「抓取最近更新」等）。
///
/// 两种情况会出现：
/// 1. debug 包（[kDebugMode] 为 true）；
/// 2. 构建时传了 `--dart-define=MASIRO_DEBUG_TOOLS=true` 的包
///    （CI 里的 Debug 打包工作流用这个开关，release 产物不会带）。
const bool showDebugTools =
    kDebugMode || bool.fromEnvironment('MASIRO_DEBUG_TOOLS');

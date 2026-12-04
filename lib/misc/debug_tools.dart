import 'package:flutter/foundation.dart';

/// 是否显示调试工具（日志页里的「抓取筛选表单」「抓取最近更新」等）。
///
/// 只在 debug 包里出现；release 包 [kDebugMode] 为 false，菜单里不会有这些入口。
const bool showDebugTools = kDebugMode;

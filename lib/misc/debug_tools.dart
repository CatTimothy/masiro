import 'package:flutter/foundation.dart';

/// 是否显示调试工具（日志页里的「抓取筛选表单」「抓取最近更新」）。
///
/// 开发/联调阶段开着，便于定位问题；**正式发布前改回 [kDebugMode]**，
/// 这样 release 包里这些入口就不存在了。
const bool showDebugTools = true;

/// 供上面开关使用，避免 analyzer 认为 kDebugMode 未被引用。
bool get debugToolsAvailable => showDebugTools || kDebugMode;

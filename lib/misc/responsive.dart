import 'package:flutter/widgets.dart';

/// 大屏阈值：宽于此值（dp）时底栏改为左侧导航栏。
const double wideScreenBreakpoint = 840;

/// 首页「最近更新」3 列网格的列数：竖屏 3 列，宽屏按宽度增加。
int homeGridColumns(double width) {
  if (width < wideScreenBreakpoint) {
    return 3;
  }
  return (width / 220).floor().clamp(3, 6);
}

/// 收藏 / 搜索结果卡片列表的列数：竖屏 1 列，横屏至少 2 列。
int listGridColumns(double width) {
  if (width < 600) {
    return 1;
  }
  if (width < wideScreenBreakpoint) {
    return 2;
  }
  return (width / 480).floor().clamp(2, 4);
}

/// 是否为「大屏」布局（平板横屏 / 桌面）。
bool isWideLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= wideScreenBreakpoint;

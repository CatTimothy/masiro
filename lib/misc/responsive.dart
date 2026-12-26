import 'package:flutter/widgets.dart';

/// 大屏阈值：宽于此值（dp）时底栏改为左侧导航栏。
const double wideScreenBreakpoint = 840;

/// 首页「最近更新」3 列网格的列数：竖屏 3 列，宽屏按宽度增加。
int homeGridColumns(double width) {
  // 竖屏固定 3 列；横屏按每张封面约 180dp 估算，最多 7 列。
  if (width < 600) {
    return 3;
  }
  return (width / 180).round().clamp(3, 7);
}

/// 收藏 / 搜索结果卡片列表的列数：竖屏 1 列，横屏至少 2 列。
///
/// 与论坛底栏保持同一列数密度，避免大屏长时间只有两列。
int listGridColumns(double width) {
  if (width < 600) {
    return 1;
  }
  if (width < wideScreenBreakpoint) {
    return 2;
  }
  return (width / 400).floor().clamp(2, 4);
}

/// 论坛底栏列表的列数：比收藏/搜索更疏，避免大屏只剩 2 列。
///
/// 手机竖屏 1 列；横屏先 2 列；大屏按每张约 400dp 估算，最多 4 列。
int forumGridColumns(double width) {
  if (width < 600) {
    return 1;
  }
  if (width < wideScreenBreakpoint) {
    return 2;
  }
  return (width / 400).floor().clamp(2, 4);
}

/// 是否为「宽屏」布局：桌面、平板，或**手机横屏**。
///
/// 手机横屏的宽度可能只有 790dp 左右，达不到 840，所以额外看方向。
bool isWideLayout(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  if (size.width >= wideScreenBreakpoint) {
    return true;
  }
  return size.width > size.height && size.width >= 600;
}

/// 真正的「大屏」（平板/桌面）：宽度达到断点。
bool isBigScreen(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return size.width >= wideScreenBreakpoint;
}

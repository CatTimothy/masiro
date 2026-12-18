import 'dart:ui' show Color;

/// 把 [Color] 转成 32 位 ARGB 整数。
///
/// [Color.toARGB32] 只在 Flutter 3.29+ 提供；这里用通道值自己算，
/// 这样在 3.27/3.24 等旧版本上也能编译（用于对比不同引擎版本构建）。
int colorToArgb32(Color color) {
  final a = (color.a * 255).round() & 0xff;
  final r = (color.r * 255).round() & 0xff;
  final g = (color.g * 255).round() & 0xff;
  final b = (color.b * 255).round() & 0xff;
  return (a << 24) | (r << 16) | (g << 8) | b;
}

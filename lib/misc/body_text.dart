import 'package:flutter/material.dart';

/// 简介、评论这类长文字相对主题字号的放大倍数。
///
/// 只放大基准字号，系统的字体大小设置照常叠加。
const double bodyTextEnlargeFactor = 1.15;

extension EnlargedTextStyle on TextStyle {
  TextStyle get enlarged => apply(fontSizeFactor: bodyTextEnlargeFactor);
}

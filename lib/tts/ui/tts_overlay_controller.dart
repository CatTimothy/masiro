import 'package:flutter/material.dart';

class TtsOverlayStyle {
  const TtsOverlayStyle({
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final Color backgroundColor;
  final Color foregroundColor;

  @override
  bool operator ==(Object other) =>
      other is TtsOverlayStyle &&
      other.backgroundColor == backgroundColor &&
      other.foregroundColor == foregroundColor;

  @override
  int get hashCode => Object.hash(backgroundColor, foregroundColor);
}

enum TtsOverlayMode { hidden, reader, background }

/// 悬浮条显隐和阅读页配色。显式模式切换，避免路由状态不同步。
class TtsOverlayController {
  TtsOverlayController._();

  static final ValueNotifier<TtsOverlayMode> mode =
      ValueNotifier<TtsOverlayMode>(TtsOverlayMode.hidden);
  static final ValueNotifier<TtsOverlayStyle> style = ValueNotifier<TtsOverlayStyle>(
    const TtsOverlayStyle(
      backgroundColor: Color(0xFF1E1E1E),
      foregroundColor: Colors.white,
    ),
  );

  static void updateStyle(TtsOverlayStyle next) {
    if (style.value != next) {
      style.value = next;
    }
  }

  static void setMode(TtsOverlayMode value) {
    if (mode.value != value) {
      mode.value = value;
    }
  }
}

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

/// 悬浮条显隐和阅读页配色。TTS 是全局会话，但悬浮条只在阅读页显示。
class TtsOverlayController {
  TtsOverlayController._();

  static final ValueNotifier<bool> readerVisible = ValueNotifier<bool>(false);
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

  static void setReaderVisible(bool value) {
    if (readerVisible.value != value) {
      readerVisible.value = value;
    }
  }
}

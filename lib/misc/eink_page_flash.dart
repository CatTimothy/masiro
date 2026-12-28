import 'dart:async';

import 'package:flutter/material.dart';

/// Full-screen e-ink refresh overlay. A page turn paints one solid white frame
/// for a short time after the new page is shown.
class EinkPageFlashController {
  final ValueNotifier<Color?> overlay = ValueNotifier<Color?>(null);

  Timer? _timer;
  int? _chapterId;
  int? _pageIndex;
  bool _hasPosition = false;

  void onPageSettled({
    required int chapterId,
    required int pageIndex,
    required bool enabled,
  }) {
    final previousChapter = _chapterId;
    final previousPage = _pageIndex;
    final hadPosition = _hasPosition;
    _chapterId = chapterId;
    _pageIndex = pageIndex;
    _hasPosition = true;
    if (!enabled || !hadPosition) {
      return;
    }
    if (previousChapter != chapterId || previousPage != pageIndex) {
      flash();
    }
  }

  void flashIfEnabled(bool enabled) {
    if (enabled) {
      flash();
    }
  }

  void flash() {
    _timer?.cancel();
    overlay.value = Colors.white;
    _timer = Timer(const Duration(milliseconds: 150), () {
      overlay.value = null;
    });
  }

  void dispose() {
    _timer?.cancel();
    overlay.dispose();
  }
}

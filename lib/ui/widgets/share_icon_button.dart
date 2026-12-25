import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/desktop_shortcut.dart';
import 'package:masiro/misc/platform.dart';

/// 顶栏分享图标：短按分享，长按加桌。
///
/// 不使用 IconButton，避免新版 Flutter 的 IconButton 自己消费长按手势，
/// 导致外层 GestureDetector 在部分平台收不到 onLongPress。
class ShareIconButton extends StatelessWidget {
  const ShareIconButton({
    super.key,
    required this.onPressed,
    required this.onLongPress,
  });

  final VoidCallback onPressed;
  final VoidCallback onLongPress;

  void _handleLongPress() {
    if (!isAndroid && !isOhos) {
      return;
    }
    if (isOhos) {
      unawaited(vibrateShortcutHaptic());
    } else {
      HapticFeedback.mediumImpact();
    }
    onLongPress();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: context.localizations().share,
      child: InkResponse(
        onTap: onPressed,
        onLongPress: _handleLongPress,
        radius: 24,
        child: const SizedBox(
          width: 48,
          height: 48,
          child: Icon(Icons.share_rounded),
        ),
      ),
    );
  }
}

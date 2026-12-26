import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

extension StringToast on String {
  void toast() {
    SmartDialog.showToast(this);
  }
}

const _actionToastTag = 'masiro-action-toast';

/// 与 showToast() 默认配置一致的 2 秒。
const _actionToastDuration = Duration(milliseconds: 2000);

Timer? _actionToastTimer;
int _actionToastSerial = 0;

/// 紧凑的底部操作提示；与首页签到 Toast 同款、同显示时长，可带「撤销」。
Future<void> showUndoToast({
  required String message,
  required FutureOr<void> Function() onUndo,
}) async {
  final serial = ++_actionToastSerial;
  _actionToastTimer?.cancel();
  await SmartDialog.dismiss(tag: _actionToastTag);
  if (serial != _actionToastSerial) {
    return;
  }
  _actionToastTimer = Timer(_actionToastDuration, () {
    if (serial == _actionToastSerial) {
      unawaited(SmartDialog.dismiss(tag: _actionToastTag));
    }
  });
  unawaited(
    SmartDialog.show<void>(
      tag: _actionToastTag,
      alignment: Alignment.bottomCenter,
      animationType: SmartAnimationType.fade,
      animationTime: const Duration(milliseconds: 200),
      maskColor: Colors.transparent,
      usePenetrate: true,
      clickMaskDismiss: false,
      keepSingle: true,
      backDismiss: false,
      builder: (context) => _UndoToast(
        message: message,
        onUndo: () async {
          _actionToastTimer?.cancel();
          await SmartDialog.dismiss(tag: _actionToastTag);
          if (serial == _actionToastSerial) {
            await onUndo();
          }
        },
      ),
    ),
  );
}

class _UndoToast extends StatelessWidget {
  const _UndoToast({required this.message, required this.onUndo});

  final String message;
  final Future<void> Function() onUndo;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 88),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Material(
          color: Colors.black87,
          elevation: 8,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      height: 1.25,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onUndo,
                  style: TextButton.styleFrom(
                    foregroundColor: colorScheme.inversePrimary,
                    minimumSize: const Size(52, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    '撤销',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/failure.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/failure_message.dart';

class ErrorMessage extends StatelessWidget {
  /// 归一化后的失败，优先于 [message] 展示。
  final Failure? failure;

  /// 直接展示的原始文案（如路由层抛出的异常），一般不应使用。
  final String? message;

  const ErrorMessage({super.key, this.failure, this.message});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final text = failure?.localizedMessage(localizations) ??
        message ??
        localizations.errorTip;
    return Material(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SelectionArea(
            child: Text(
              text,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:math' as math;

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/failure.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/ui/widgets/error_message.dart';

/// 占满可用高度的可下拉刷新错误页，保证提示上下居中。
class RefreshableErrorView extends StatelessWidget {
  const RefreshableErrorView({
    super.key,
    required this.onRefresh,
    this.controller,
    this.failure,
    this.message,
    this.padding = const EdgeInsets.all(20),
  });

  final FutureOr<void> Function() onRefresh;
  final EasyRefreshController? controller;
  final Failure? failure;
  final String? message;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final resolved = padding.resolve(Directionality.of(context));
        final minHeight = constraints.maxHeight.isFinite
            ? math.max(0.0, constraints.maxHeight - resolved.vertical)
            : 0.0;
        return EasyRefresh(
          controller: controller,
          header: classicHeader(context),
          onRefresh: onRefresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: resolved,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: minHeight),
                child: Center(
                  child: ErrorMessage(failure: failure, message: message),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

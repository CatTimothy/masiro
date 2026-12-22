import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';

/// 设置页入口：消息推送、后台保活与系统通知权限。
class NoticePushCard extends StatelessWidget {
  const NoticePushCard({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Card(
      clipBehavior: Clip.hardEdge,
      child: ListTile(
        leading: const Icon(Icons.notifications_active_rounded),
        title: Text(localizations.noticePushSettings),
        subtitle: Text(localizations.noticePushEnableHint),
        onTap: () => context.push(RoutePath.noticePush),
      ),
    );
  }
}

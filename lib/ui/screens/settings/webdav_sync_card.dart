import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';

/// 设置页的「WebDAV 同步」入口。
class WebDavSyncCard extends StatelessWidget {
  const WebDavSyncCard({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Card(
      clipBehavior: Clip.hardEdge,
      child: ListTile(
        leading: const Icon(Icons.cloud_sync_rounded),
        title: Text(localizations.webDavSyncTitle),
        subtitle: Text(localizations.webDavSyncSubtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => context.push(RoutePath.webDavSync),
      ),
    );
  }
}

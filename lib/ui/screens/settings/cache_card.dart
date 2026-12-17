import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';

/// 「更多 → 设置」里的缓存清理入口。
class CacheCard extends StatelessWidget {
  const CacheCard({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Card(
      child: ListTile(
        leading: const Icon(Icons.cleaning_services_rounded),
        title: Text(localizations.cacheClean),
        subtitle: const Text('查看各类缓存占用，按需清理'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => context.push(RoutePath.cacheClean),
      ),
    );
  }
}

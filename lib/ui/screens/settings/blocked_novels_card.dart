import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/novel_blacklist_store.dart';
import 'package:masiro/misc/router.dart';

/// 设置页里的「屏蔽列表」入口。
class BlockedNovelsCard extends StatefulWidget {
  const BlockedNovelsCard({super.key});

  @override
  State<BlockedNovelsCard> createState() => _BlockedNovelsCardState();
}

class _BlockedNovelsCardState extends State<BlockedNovelsCard> {
  final _store = NovelBlacklistStore.instance;

  @override
  void initState() {
    super.initState();
    _store.addListener(_onChanged);
    unawaited(_store.ensureLoaded());
  }

  @override
  void dispose() {
    _store.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.hardEdge,
      child: ListTile(
        leading: const Icon(Icons.block_rounded),
        title: const Text('屏蔽列表'),
        subtitle: Text('已屏蔽 ${_store.entries.length} 本小说'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => context.push(RoutePath.blockedNovels),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/sync_cubit.dart';
import 'package:masiro/data/sync/sync_failure.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/sync_l10n.dart';

enum _SyncFailureAction { close, retry, tasks }

/// 只在首页/收藏页挂载的失败弹窗监听器。其它页面没有这个监听器，因此同步失败
/// 只记录到日志和任务状态，不会打断当前页面。
class SyncFailureHost extends StatefulWidget {
  const SyncFailureHost({required this.child, super.key});

  final Widget child;

  @override
  State<SyncFailureHost> createState() => _SyncFailureHostState();
}

class _SyncFailureHostState extends State<SyncFailureHost> {
  StreamSubscription<SyncFailure>? _subscription;
  bool _showing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _subscription ??= context.read<SyncCubit>().failures.listen(_onFailure);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _onFailure(SyncFailure failure) async {
    if (!mounted || _showing) {
      return;
    }
    // 首页/收藏页被别的路由压住时仍然 mounted；只有当前可见的首页/收藏页才弹。
    if (ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _showing = true;
    final localizations = context.localizations();
    final action = await showDialog<_SyncFailureAction>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(
          Icons.cloud_off_rounded,
          color: Theme.of(dialogContext).colorScheme.error,
        ),
        title: Text(localizations.webDavSyncErrorTitle),
        content: Text(syncFailureMessage(localizations, failure.kind)),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(_SyncFailureAction.close),
            child: Text(localizations.close),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(_SyncFailureAction.tasks),
            child: Text(localizations.webDavViewTasks),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(_SyncFailureAction.retry),
            child: Text(localizations.webDavRetry),
          ),
        ],
      ),
    );
    _showing = false;
    if (!mounted) {
      return;
    }
    switch (action) {
      case _SyncFailureAction.retry:
        await context.read<SyncCubit>().syncNow();
      case _SyncFailureAction.tasks:
        await context.push(RoutePath.syncTasks);
      case _SyncFailureAction.close:
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

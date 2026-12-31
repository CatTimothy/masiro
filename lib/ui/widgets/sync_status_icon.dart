import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/sync_cubit.dart';
import 'package:masiro/data/sync/sync_service.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/haptic.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/sync_l10n.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

/// 首页/收藏页右上角的同步状态入口。短按同步，长按打开任务页。
class SyncStatusIcon extends StatelessWidget {
  const SyncStatusIcon({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return BlocBuilder<SyncCubit, SyncViewState>(
      buildWhen: (previous, current) =>
          previous.indicator != current.indicator ||
          previous.initialized != current.initialized,
      builder: (context, state) {
        final scheme = Theme.of(context).colorScheme;
        final label = syncIndicatorLabel(localizations, state.indicator);
        final Widget icon;
        if (state.indicator == SyncIndicator.syncing) {
          icon = SizedBox(
            width: 22,
            height: 22,
            child: Stack(
              alignment: Alignment.center,
              children: [
                AppLoadingIndicator(
                  strokeWidth: 2,
                  color: scheme.primary,
                ),
                Icon(
                  Icons.cloud_sync_rounded,
                  size: 12,
                  color: scheme.primary,
                ),
              ],
            ),
          );
        } else if (state.indicator == SyncIndicator.pending) {
          icon = Badge(
            smallSize: 8,
            backgroundColor: scheme.tertiary,
            child: Icon(
              Icons.cloud_upload_outlined,
              color: scheme.onSurfaceVariant,
            ),
          );
        } else if (state.indicator == SyncIndicator.synced) {
          icon = Icon(Icons.cloud_done_outlined, color: scheme.primary);
        } else if (state.indicator == SyncIndicator.error) {
          icon = Icon(Icons.cloud_off_rounded, color: scheme.error);
        } else {
          icon = Icon(
            Icons.cloud_queue_rounded,
            color: scheme.onSurfaceVariant,
          );
        }

        return Tooltip(
          message: label,
          child: InkResponse(
            onTap: state.indicator == SyncIndicator.syncing
                ? null
                : () => _onTap(context),
            onLongPress: () {
              triggerLongPressHaptic();
              unawaited(_onLongPress(context));
            },
            radius: 24,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Center(
                child: AnimatedSwitcher(
                  duration: motionDuration(
                    context,
                    const Duration(milliseconds: 180),
                  ),
                  child: KeyedSubtree(
                    key: ValueKey<SyncIndicator>(state.indicator),
                    child: icon,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _onTap(BuildContext context) async {
    final cubit = context.read<SyncCubit>();
    if (!cubit.state.isConfigured) {
      await context.push(RoutePath.webDavSync);
      return;
    }
    await cubit.syncNow();
  }

  Future<void> _onLongPress(BuildContext context) async {
    await context.push(RoutePath.syncTasks);
  }
}

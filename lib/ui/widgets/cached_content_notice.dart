import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/failure.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/failure_message.dart';

/// 联网失败、正在显示本机保存的内容时的提示条：原因、保存时间与重试。
class CachedContentNotice extends StatelessWidget {
  const CachedContentNotice({
    super.key,
    required this.failure,
    this.savedAt,
    required this.onRetry,
  });

  final Failure failure;
  final DateTime? savedAt;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final scheme = Theme.of(context).colorScheme;
    final time = savedAt?.toLocal();
    final material = MaterialLocalizations.of(context);
    return Material(
      color: scheme.surfaceContainerHighest,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
          child: Row(
            children: [
              const Icon(Icons.cloud_off_rounded, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  [
                    failure.localizedMessage(localizations),
                    if (time != null)
                      localizations.novelDetailCachedAt(
                        '${material.formatShortDate(time)} '
                        '${material.formatTimeOfDay(TimeOfDay.fromDateTime(time))}',
                      ),
                  ].join('\n'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              TextButton(
                onPressed: onRetry,
                child: Text(localizations.retry),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

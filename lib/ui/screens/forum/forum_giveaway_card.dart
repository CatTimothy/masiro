import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:masiro/data/network/forum_parser.dart';
import 'package:masiro/misc/context.dart';

/// 撒币帖正文下方的发放情况。
class ForumGiveawayCard extends StatelessWidget {
  const ForumGiveawayCard({super.key, required this.giveaway});

  final ForumGiveaway giveaway;

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final number = NumberFormat.decimalPattern();
    final count = giveaway.count;
    final remaining = giveaway.remaining;
    final won = giveaway.won;
    final stats = [
      if (giveaway.total case final total?)
        (localizations.giveawayTotal, '${number.format(total)}G'),
      if (giveaway.each case final each?)
        (localizations.giveawayEach, '${number.format(each)}G'),
      if (giveaway.rate case final rate?)
        (localizations.giveawayRate, '${number.format(rate)}%'),
      if (count != null)
        (localizations.giveawayCount, number.format(count)),
      if (remaining != null)
        (localizations.giveawayRemaining, number.format(remaining)),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: colors.onSecondaryContainer),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.redeem_rounded,
                  size: 20,
                  color: colors.onSecondaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    localizations.forumTypeCoin,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(color: colors.onSecondaryContainer),
                  ),
                ),
                if (won != null)
                  Text(
                    localizations.giveawayWon('${number.format(won)}G'),
                    style: theme.textTheme.titleSmall
                        ?.copyWith(color: colors.primary),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 20,
              runSpacing: 8,
              children: [
                for (final (label, value) in stats)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: colors.onSecondaryContainer),
                      ),
                      Text(
                        value,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(color: colors.onSecondaryContainer),
                      ),
                    ],
                  ),
              ],
            ),
            if (count != null && count > 0 && remaining != null) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: (remaining / count).clamp(0.0, 1.0),
                minHeight: 6,
                borderRadius: BorderRadius.circular(3),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

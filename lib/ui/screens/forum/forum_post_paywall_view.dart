import 'package:flutter/material.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/network/forum_parser.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/widgets/cached_image.dart';

/// 付费帖支付页，布局与章节付费页保持一致。
class ForumPostPaywallView extends StatefulWidget {
  const ForumPostPaywallView({
    super.key,
    required this.paywall,
    required this.onPaid,
  });

  final ForumPostPaywall paywall;
  final Future<void> Function() onPaid;

  @override
  State<ForumPostPaywallView> createState() => _ForumPostPaywallViewState();
}

class _ForumPostPaywallViewState extends State<ForumPostPaywallView> {
  bool _paying = false;

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final paywall = widget.paywall;
    final title = paywall.title.trim().isEmpty
        ? '#${paywall.postId}'
        : ZhConversion.convert(paywall.title.trim());
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _infoLine(
                context,
                label: localizations.forumPaywallPostLabel,
                value: title,
              ),
              const SizedBox(height: 24),
              Center(
                child: CachedImage(
                  url: '/images/打钱.png'.toUrl(),
                  width: 280,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                '${localizations.forumPaywallCostPrefix} ${paywall.cost}G',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (paywall.hint.contains('概率') ||
                  paywall.hint.contains('剩余')) ...[
                const SizedBox(height: 8),
                Text(
                  ZhConversion.convert(paywall.hint),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _paying ? null : _pay,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                child: Text(
                  _paying ? localizations.isPaying : localizations.payNow,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoLine(
    BuildContext context, {
    required String label,
    required String value,
  }) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.bodyLarge),
        Expanded(
          child: Text(
            value,
            style: theme.textTheme.bodyLarge,
          ),
        ),
      ],
    );
  }

  Future<void> _pay() async {
    final localizations = context.localizations();
    final paywall = widget.paywall;
    if (_paying) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(localizations.payConfirmTitle),
        content: Text(localizations.payConfirmMessage(paywall.cost)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(localizations.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(localizations.confirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() => _paying = true);
    try {
      final result = await getIt<MasiroRepository>().purchasePaidPost(paywall);
      if (!mounted) {
        return;
      }
      result.toast();
      await widget.onPaid();
      if (mounted) {
        setState(() => _paying = false);
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      toFailure(error).localizedMessage(localizations).toast();
      setState(() => _paying = false);
    }
  }
}

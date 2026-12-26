import 'package:flutter/material.dart';
import 'package:masiro/misc/context.dart';

/// 打赏弹窗：显示税率表 + 金额输入，确认后返回金额（G）。
class RewardDialog extends StatefulWidget {
  const RewardDialog({super.key, this.initialCost});

  final int? initialCost;

  @override
  State<RewardDialog> createState() => _RewardDialogState();
}

class _RewardDialogState extends State<RewardDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialCost?.toString() ?? '',
  );
  String? _error;

  /// 常用金额（G），点一下填入输入框。
  static const _quickAmounts = [1, 5, 10, 20, 50, 100];

  void _pick(int amount) {
    final text = '$amount';
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() => _error = null);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = int.tryParse(_controller.text.trim());
    if (value == null || value <= 0) {
      setState(() => _error = '请输入大于 0 的整数金额');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final textTheme = context.textTheme();
    return AlertDialog(
      title: Row(
        children: [
          Expanded(child: Text(localizations.reward)),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(localizations.rewardTaxTitle, style: textTheme.titleSmall),
          const SizedBox(height: 8),
          Table(
            border: TableBorder.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
            columnWidths: const {
              0: FlexColumnWidth(),
              1: FlexColumnWidth(),
            },
            children: [
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text(
                      localizations.rewardTaxPrincipal,
                      style: textTheme.bodyMedium,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text(
                      localizations.rewardTaxAmount,
                      style: textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text('≤ 100', style: textTheme.bodyMedium),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text('1', style: textTheme.bodyMedium),
                  ),
                ],
              ),
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text('> 100', style: textTheme.bodyMedium),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text('1 + 1% × 本金', style: textTheme.bodyMedium),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: InputDecoration(
              hintText: localizations.rewardAmountHint,
              errorText: _error,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final amount in _quickAmounts)
                ActionChip(
                  label: Text('$amount G'),
                  onPressed: () => _pick(amount),
                ),
            ],
          ),
        ],
      ),
      actions: [
        FilledButton(
          onPressed: _submit,
          child: Text(localizations.confirm),
        ),
      ],
    );
  }
}

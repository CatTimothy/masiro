import 'package:flutter/material.dart';
import 'package:masiro/misc/context.dart';

typedef ForumRatingDraft = ({int point, String memo, bool sendNotice});

/// 帖子评分弹窗：默认 10 分，范围 10~30，可填写理由并选择是否通知作者。
class ForumRateDialog extends StatefulWidget {
  const ForumRateDialog({super.key});

  @override
  State<ForumRateDialog> createState() => _ForumRateDialogState();
}

class _ForumRateDialogState extends State<ForumRateDialog> {
  final _pointController = TextEditingController(text: '10');
  final _reasonController = TextEditingController();
  bool _sendNotice = false;
  String? _pointError;
  String? _reasonError;

  @override
  void dispose() {
    _pointController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  void _submit() {
    final point = int.tryParse(_pointController.text.trim());
    final reason = _reasonController.text.trim();
    if (point == null || point < 10 || point > 30) {
      setState(() {
        _pointError = context.localizations().ratingRange;
        _reasonError = null;
      });
      return;
    }
    if (reason.isEmpty) {
      setState(() {
        _pointError = null;
        _reasonError = context.localizations().ratingReasonEmpty;
      });
      return;
    }
    Navigator.of(context).pop<ForumRatingDraft>(
      (point: point, memo: reason, sendNotice: _sendNotice),
    );
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return AlertDialog(
      title: Text(localizations.rating),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(localizations.ratingHint),
            const SizedBox(height: 6),
            Text(
              localizations.ratingRange,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pointController,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: localizations.ratingScore,
                errorText: _pointError,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reasonController,
              maxLength: 20,
              decoration: InputDecoration(
                labelText: localizations.ratingReason,
                hintText: localizations.ratingReasonHint,
                errorText: _reasonError,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: _sendNotice,
              onChanged: (value) {
                setState(() => _sendNotice = value ?? false);
              },
              title: Text(localizations.ratingSendNotice),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(localizations.cancel),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(localizations.confirm),
        ),
      ],
    );
  }
}

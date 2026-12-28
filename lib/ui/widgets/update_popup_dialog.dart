import 'package:flutter/material.dart';
import 'package:masiro/misc/context.dart';

class UpdatePopupDialog extends StatefulWidget {
  final String version;
  final List<String> notes;

  const UpdatePopupDialog({
    super.key,
    required this.version,
    required this.notes,
  });

  @override
  State<UpdatePopupDialog> createState() => _UpdatePopupDialogState();
}

class _UpdatePopupDialogState extends State<UpdatePopupDialog> {
  bool _dontRemind = false;

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return PopScope(
      canPop: false,
      child: AlertDialog(
        scrollable: true,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(localizations.updatePopupTitle),
            const SizedBox(height: 4),
            Text(
              '${localizations.currentVersion}: ${widget.version}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final note in widget.notes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('• $note'),
                ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _dontRemind,
                onChanged: (value) {
                  setState(() => _dontRemind = value ?? false);
                },
                title: Text(localizations.updatePopupDontRemind),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(_dontRemind),
            child: Text(localizations.close),
          ),
        ],
      ),
    );
  }
}

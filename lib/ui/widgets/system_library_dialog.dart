import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/system_library.dart';
import 'package:masiro/misc/toast.dart';

/// 提醒缺少系统库；返回是否勾选了「之后不再提醒」。
Future<bool> showSystemLibraryDialog(
  BuildContext context, {
  required List<SystemLibrary> missing,
  required String? installCommand,
  bool showDontRemind = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => SystemLibraryDialog(
      missing: missing,
      installCommand: installCommand,
      showDontRemind: showDontRemind,
    ),
  );
  return result ?? false;
}

class SystemLibraryDialog extends StatefulWidget {
  const SystemLibraryDialog({
    super.key,
    required this.missing,
    required this.installCommand,
    this.showDontRemind = false,
  });

  final List<SystemLibrary> missing;

  /// 为 `null` 时只显示说明，不显示命令。
  final String? installCommand;
  final bool showDontRemind;

  @override
  State<SystemLibraryDialog> createState() => _SystemLibraryDialogState();
}

class _SystemLibraryDialogState extends State<SystemLibraryDialog> {
  bool _dontRemind = false;

  @override
  Widget build(BuildContext context) {
    final l = context.localizations();
    final theme = Theme.of(context);
    final command = widget.installCommand;
    return AlertDialog(
      scrollable: true,
      icon: const Icon(Icons.extension_off_outlined),
      title: Text(l.systemLibraryMissingTitle),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final library in widget.missing)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  switch (library) {
                    SystemLibrary.mpv => l.systemLibraryMpv,
                    SystemLibrary.espeak => l.systemLibraryEspeak,
                    SystemLibrary.xdgOpen => l.systemLibraryXdgOpen,
                  },
                ),
              ),
            Text(l.systemLibraryOthersFine),
            const SizedBox(height: 12),
            if (command == null)
              Text(l.systemLibraryInstallGeneric)
            else ...[
              Text(l.systemLibraryInstallHint),
              const SizedBox(height: 8),
              Material(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          command,
                          style: const TextStyle(fontFamily: 'monospace'),
                        ),
                      ),
                      IconButton(
                        tooltip: l.copyText,
                        icon: const Icon(Icons.copy_rounded),
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: command));
                          l.copied.toast();
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (widget.showDontRemind)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _dontRemind,
                onChanged: (value) =>
                    setState(() => _dontRemind = value ?? false),
                title: Text(l.updatePopupDontRemind),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(_dontRemind),
          child: Text(l.close),
        ),
      ],
    );
  }
}

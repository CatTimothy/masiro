import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/webdav_qr_transfer.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// 生成并展示 WebDAV 配置二维码；PIN 与二维码一起显示，但不会写进二维码明文。
Future<void> showWebDavQrDialog(
  BuildContext context,
  WebDavQrPayload payload,
) {
  return showDialog<void>(
    context: context,
    builder: (_) => _WebDavQrDialog(payload: payload),
  );
}

class _WebDavQrDialog extends StatefulWidget {
  const _WebDavQrDialog({required this.payload});

  final WebDavQrPayload payload;

  @override
  State<_WebDavQrDialog> createState() => _WebDavQrDialogState();
}

class _WebDavQrDialogState extends State<_WebDavQrDialog> {
  String? _pin;
  String? _uri;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final pin = generateWebDavPin();
      final uri = await Future<String>(
        () => encodeWebDavQr(widget.payload, pin),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _pin = pin;
        _uri = uri;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final pin = _pin;
    final uri = _uri;
    return AlertDialog(
      title: Text(localizations.webDavQrTitle),
      content: SizedBox(
        width: 300,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: SizedBox(
                  width: 220,
                  height: 220,
                  child: uri == null
                      ? const Center(child: AppLoadingIndicator())
                      : QrImageView(
                          data: uri,
                          version: QrVersions.auto,
                          size: 220,
                          backgroundColor: Colors.white,
                        ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                localizations.webDavQrPin,
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 6),
              SelectableText(
                pin == null ? '— — — — — —' : pin.split('').join(' '),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 4,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 18,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      localizations.webDavQrWarning,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: pin == null
              ? null
              : () async {
                  await Clipboard.setData(ClipboardData(text: pin));
                  if (context.mounted) {
                    context.localizations().webDavQrCopied.toast();
                  }
                },
          child: Text(localizations.webDavQrCopyPin),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(localizations.close),
        ),
      ],
    );
  }
}

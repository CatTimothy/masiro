import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/webdav_qr_transfer.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

const _scanChannel = MethodChannel('com.qingnovel.masiro/scan');

bool get canScanWebDavQr {
  if (isOhos) {
    return true;
  }
  return Platform.isAndroid || Platform.isIOS;
}

Future<String?> _scanRaw(BuildContext context) async {
  if (isOhos) {
    try {
      final result = await _scanChannel.invokeMethod<String>('scan');
      return result;
    } on PlatformException catch (error) {
      if (context.mounted) {
        final text = error.code == 'SCAN_INVALID_RESULT'
            ? context.localizations().webDavQrMalformed
            : context.localizations().webDavQrCameraUnavailable;
        text.toast();
      }
      return null;
    } catch (_) {
      if (context.mounted) {
        context.localizations().webDavQrCameraUnavailable.toast();
      }
      return null;
    }
  }
  if (!Platform.isAndroid && !Platform.isIOS) {
    return null;
  }
  return Navigator.of(context).push<String>(
    MaterialPageRoute<String>(builder: (_) => const _WebDavQrScanPage()),
  );
}

/// 扫码、输入 PIN 并解密；返回 null 表示用户取消或识别失败。
Future<WebDavQrPayload?> scanWebDavQr(BuildContext context) async {
  final raw = await _scanRaw(context);
  if (raw == null || raw.trim().isEmpty || !context.mounted) {
    return null;
  }
  if (!isWebDavQrUri(raw)) {
    context.localizations().webDavQrInvalid.toast();
    return null;
  }
  final pin = await _promptPin(context);
  if (pin == null || pin.isEmpty || !context.mounted) {
    return null;
  }
  try {
    return await Future<WebDavQrPayload>(
      () => decodeWebDavQr(raw, pin),
    );
  } on WebDavQrException catch (error) {
    if (!context.mounted) {
      return null;
    }
    final localizations = context.localizations();
    final text = switch (error.kind) {
      WebDavQrError.notWebDavQr => localizations.webDavQrInvalid,
      WebDavQrError.unsupportedVersion => localizations.webDavQrUnsupported,
      WebDavQrError.malformed => localizations.webDavQrMalformed,
      WebDavQrError.wrongPinOrTampered => localizations.webDavQrWrongPin,
    };
    text.toast();
    return null;
  } catch (_) {
    if (context.mounted) {
      context.localizations().webDavQrMalformed.toast();
    }
    return null;
  }
}

Future<WebDavQrPayload?> scanAndConfirmWebDavQr(BuildContext context) async {
  final payload = await scanWebDavQr(context);
  if (payload == null || !context.mounted) {
    return null;
  }
  final localizations = context.localizations();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(localizations.webDavQrImportConfirm),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(localizations.webDavQrImportConfirmHint),
          const SizedBox(height: 12),
          SelectableText(
            '${localizations.webDavAddress}: ${payload.url}\n'
            '${localizations.webDavUsername}: ${payload.username}\n'
            '${localizations.webDavPassword}: ••••••••\n'
            '${localizations.webDavSyncPassword}: ••••••••',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(localizations.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(localizations.importAction),
        ),
      ],
    ),
  );
  return (confirmed ?? false) ? payload : null;
}

Future<String?> _promptPin(BuildContext context) async {
  final localizations = context.localizations();
  final controller = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(localizations.webDavQrPinPrompt),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            localizations.webDavQrPinHint,
            style: Theme.of(dialogContext).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              counterText: '',
            ),
            style: const TextStyle(fontSize: 24, letterSpacing: 6),
            textAlign: TextAlign.center,
            onSubmitted: (value) {
              if (value.trim().isNotEmpty) {
                Navigator.of(dialogContext).pop(value.trim());
              }
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(localizations.cancel),
        ),
        FilledButton(
          onPressed: () {
            final value = controller.text.trim();
            if (value.isNotEmpty) {
              Navigator.of(dialogContext).pop(value);
            }
          },
          child: Text(localizations.confirm),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}

class _WebDavQrScanPage extends StatefulWidget {
  const _WebDavQrScanPage();

  @override
  State<_WebDavQrScanPage> createState() => _WebDavQrScanPageState();
}

class _WebDavQrScanPageState extends State<_WebDavQrScanPage> {
  bool _handled = false;

  void _onDetect(BarcodeCapture capture) {
    if (_handled) {
      return;
    }
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw != null && isWebDavQrUri(raw)) {
        _handled = true;
        Navigator.of(context).pop(raw);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Scaffold(
      appBar: AppBar(title: Text(localizations.webDavQrScanTitle)),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            onDetect: _onDetect,
            errorBuilder: (context, error, child) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    '${localizations.webDavQrCameraUnavailable}\n${error.errorDetails?.message ?? ''}',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            },
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              margin: const EdgeInsets.only(bottom: 48),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                localizations.webDavQrScanHint,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

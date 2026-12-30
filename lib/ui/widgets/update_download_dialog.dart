import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:masiro/data/network/update_checker.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/system_library.dart';
import 'package:masiro/misc/update_file_opener.dart';
import 'package:path_provider/path_provider.dart';

class UpdateDownloadDialog extends StatefulWidget {
  const UpdateDownloadDialog({
    super.key,
    required this.asset,
  });

  final AppUpdateAsset asset;

  @override
  State<UpdateDownloadDialog> createState() => _UpdateDownloadDialogState();
}

class _UpdateDownloadDialogState extends State<UpdateDownloadDialog> {
  final _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(minutes: 10),
      headers: const {'User-Agent': 'masiro-app'},
    ),
  );
  final _cancelToken = CancelToken();
  bool _started = false;
  bool _opening = false;
  int _received = 0;
  double? _total;
  String? _error;

  @override
  void initState() {
    super.initState();
    _total = widget.asset.size?.toDouble();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_start());
      }
    });
  }

  @override
  void dispose() {
    if (!_cancelToken.isCancelled) {
      _cancelToken.cancel('disposed');
    }
    super.dispose();
  }

  Future<void> _start() async {
    if (_started) {
      return;
    }
    _started = true;
    final localizations = context.localizations();
    final dir = Directory('${(await getTemporaryDirectory()).path}/updates');
    final safeName = widget.asset.name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final part = File('${dir.path}/$safeName.part');
    final target = File('${dir.path}/$safeName');
    try {
      await dir.create(recursive: true);
      if (await part.exists()) {
        await part.delete();
      }
      await _dio.download(
        widget.asset.downloadUrl,
        part.path,
        cancelToken: _cancelToken,
        onReceiveProgress: (received, total) {
          if (!mounted) {
            return;
          }
          setState(() {
            _received = received;
            if (total > 0) {
              _total = total.toDouble();
            }
          });
        },
      );
      if (!mounted) {
        return;
      }
      if (await target.exists()) {
        await target.delete();
      }
      final file = await part.rename(target.path);
      setState(() => _opening = true);
      await _verify(file);
      if (!mounted) {
        return;
      }
      await installOrOpenUpdateFile(file.path);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } on DioException catch (error) {
      if (CancelToken.isCancel(error)) {
        await _cleanup(part, target);
        if (mounted) {
          Navigator.of(context).pop(false);
        }
        return;
      }
      await _cleanup(part, target);
      if (mounted) {
        setState(() {
          _opening = false;
          _error = localizations.operationFailed;
        });
      }
    } catch (error) {
      if (error is _VerifyException) {
        await _cleanup(part, target);
      }
      if (!mounted) {
        return;
      }
      final message = error is _VerifyException
          ? localizations.updateVerifyFailed
          : [
              localizations.updateOpenFailed,
              target.path,
              // Linux 缺少 xdg-open 时说明原因和安装命令。
              if (SystemLibraries.isMissing(SystemLibrary.xdgOpen)) ...[
                localizations.systemLibraryXdgOpen,
                SystemLibraries.installCommand([SystemLibrary.xdgOpen]) ??
                    localizations.systemLibraryInstallGeneric,
              ],
            ].join('\n');
      setState(() {
        _opening = false;
        _error = message;
      });
    }
  }

  Future<void> _verify(File file) async {
    final size = widget.asset.size;
    if (size != null && await file.length() != size) {
      await file.delete();
      throw const _VerifyException();
    }
    final digest = widget.asset.digest;
    if (digest != null && digest.contains(':')) {
      final expected = digest.split(':').last.trim().toLowerCase();
      final actual = (await sha256.bind(file.openRead()).first).toString();
      if (actual != expected) {
        await file.delete();
        throw const _VerifyException();
      }
    }
  }

  Future<void> _cleanup(File part, File target) async {
    try {
      if (await part.exists()) {
        await part.delete();
      }
    } catch (_) {}
    try {
      if (await target.exists()) {
        await target.delete();
      }
    } catch (_) {}
  }

  void _cancel() {
    if (!_cancelToken.isCancelled) {
      _cancelToken.cancel('user_cancelled');
    }
    Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final total = _total;
    final progress = total != null && total > 0
        ? (_received / total).clamp(0.0, 1.0).toDouble()
        : null;
    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text(
          _opening
              ? localizations.updateDownloadComplete
              : localizations.updateDownloading,
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.asset.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(value: _opening ? 1 : progress),
              const SizedBox(height: 8),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                )
              else if (_opening)
                Text(localizations.updateDownloadComplete)
              else
                Text(
                  progress == null
                      ? '${(_received / 1024 / 1024).toStringAsFixed(1)} MB'
                      : '${(progress * 100).toStringAsFixed(1)}% · '
                            '${(_received / 1024 / 1024).toStringAsFixed(1)}'
                            ' / ${(total! / 1024 / 1024).toStringAsFixed(1)} MB',
                ),
            ],
          ),
        ),
        actions: [
          if (_error != null)
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(localizations.close),
            )
          else if (!_opening)
            TextButton(
              onPressed: _cancel,
              child: Text(localizations.cancel),
            ),
        ],
      ),
    );
  }
}

class _VerifyException implements Exception {
  const _VerifyException();
}

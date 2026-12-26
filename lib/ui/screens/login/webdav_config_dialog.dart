import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/sync_cubit.dart';
import 'package:masiro/data/sync/sync_config.dart';
import 'package:masiro/data/sync/sync_failure.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/sync_l10n.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/webdav_qr_scanner.dart';
import 'package:masiro/misc/webdav_qr_transfer.dart';
import 'package:masiro/ui/screens/settings/webdav_qr_dialog.dart';

enum _WebDavQuickResult { saved, more }

/// 登录页的紧凑 WebDAV 配置入口。
Future<void> showWebDavConfigDialog(BuildContext context) async {
  final initial = context.read<SyncCubit>().state.config;
  final result = await showDialog<_WebDavQuickResult>(
    context: context,
    builder: (dialogContext) => _WebDavConfigDialog(initial: initial),
  );
  if (!context.mounted) {
    return;
  }
  if (result == _WebDavQuickResult.more) {
    await context.push(RoutePath.webDavSync);
  }
}

class _WebDavConfigDialog extends StatefulWidget {
  const _WebDavConfigDialog({required this.initial});

  final SyncConfig initial;

  @override
  State<_WebDavConfigDialog> createState() => _WebDavConfigDialogState();
}

class _WebDavConfigDialogState extends State<_WebDavConfigDialog> {
  late final TextEditingController _urlController;
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;
  late final TextEditingController _syncPasswordController;

  bool _busy = false;
  bool _testSuccess = false;
  SyncFailure? _testFailure;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.initial.url);
    _usernameController = TextEditingController(text: widget.initial.username);
    _passwordController = TextEditingController(text: widget.initial.password);
    _syncPasswordController = TextEditingController(
      text: widget.initial.syncPassword,
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _syncPasswordController.dispose();
    super.dispose();
  }

  SyncConfig get _config => SyncConfig(
        url: _urlController.text.trim(),
        username: _usernameController.text,
        password: _passwordController.text,
        syncPassword: _syncPasswordController.text,
        mode: widget.initial.mode,
        retentionMode: widget.initial.retentionMode,
        retentionAll: widget.initial.retentionAll,
        retentionPerPlatform: widget.initial.retentionPerPlatform,
        enabledCategories: widget.initial.enabledCategories,
      );

  bool _validate() {
    if (_urlController.text.trim().isEmpty ||
        _syncPasswordController.text.isEmpty) {
      context.localizations().webDavInvalidConfig.toast();
      return false;
    }
    return true;
  }

  Future<void> _test() async {
    if (!_validate() || _busy) {
      return;
    }
    setState(() {
      _busy = true;
      _testSuccess = false;
      _testFailure = null;
    });
    final failure = await context.read<SyncCubit>().testConnection(_config);
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _testFailure = failure;
      _testSuccess = failure == null;
    });
    final localizations = context.localizations();
    if (failure == null) {
      localizations.webDavTestSuccess.toast();
    } else {
      syncFailureMessage(localizations, failure.kind).toast();
    }
  }

  Future<void> _save({bool openAdvanced = false}) async {
    if (!_validate() || _busy) {
      return;
    }
    setState(() => _busy = true);
    await context.read<SyncCubit>().saveConfig(_config);
    if (!mounted) {
      return;
    }
    if (!openAdvanced) {
      context.localizations().webDavConfigSaved.toast();
    }
    Navigator.of(context).pop(
      openAdvanced ? _WebDavQuickResult.more : _WebDavQuickResult.saved,
    );
  }

  Future<void> _exportQr() async {
    if (!_validate()) {
      return;
    }
    await showWebDavQrDialog(
      context,
      WebDavQrPayload(
        url: _urlController.text.trim(),
        username: _usernameController.text,
        password: _passwordController.text,
        syncPassword: _syncPasswordController.text,
      ),
    );
  }

  Future<void> _importQr() async {
    if (_busy) {
      return;
    }
    final payload = await scanAndConfirmWebDavQr(context);
    if (payload == null || !mounted) {
      return;
    }
    _urlController.text = payload.url;
    _usernameController.text = payload.username;
    _passwordController.text = payload.password;
    _syncPasswordController.text = payload.syncPassword;
    setState(() {});
    await _save();
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final failure = _testFailure;
    return AlertDialog(
      title: Text(localizations.webDavConfigTitle),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _urlController,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: localizations.webDavAddress,
                  hintText: localizations.webDavAddressHint,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _usernameController,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: localizations.webDavUsername,
                  hintText: localizations.webDavUsernameHint,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passwordController,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: localizations.webDavPassword,
                  hintText: localizations.webDavPasswordHint,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _syncPasswordController,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: localizations.webDavSyncPassword,
                  hintText: localizations.webDavSyncPasswordHint,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                localizations.webDavSyncPasswordWarning,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (failure != null) ...[
                const SizedBox(height: 8),
                Text(
                  syncFailureMessage(localizations, failure.kind),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ] else if (_testSuccess) ...[
                const SizedBox(height: 8),
                Text(
                  localizations.webDavTestSuccess,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (canScanWebDavQr)
                    TextButton.icon(
                      onPressed: _busy ? null : _importQr,
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      label: Text(localizations.webDavQrImport),
                    ),
                  TextButton.icon(
                    onPressed: _busy ? null : _exportQr,
                    icon: const Icon(Icons.qr_code_2_rounded),
                    label: Text(localizations.webDavQrExport),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _busy
                      ? null
                      : () => _save(openAdvanced: true),
                  child: Text(localizations.webDavMoreSettings),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy
              ? null
              : () => Navigator.of(context).pop(),
          child: Text(localizations.cancel),
        ),
        OutlinedButton(
          onPressed: _busy ? null : _test,
          child: Text(localizations.webDavTestConnection),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(localizations.webDavSave),
        ),
      ],
    );
  }
}

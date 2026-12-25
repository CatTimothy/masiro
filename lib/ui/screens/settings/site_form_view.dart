import 'dart:async';

import 'package:flutter/material.dart';
import 'package:masiro/data/network/site_form_parser.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/toast.dart';

/// 通用站点表单：阅读设置、发帖类申请、拍卖新增等页面都可复用。
class SiteFormView extends StatefulWidget {
  const SiteFormView({
    super.key,
    required this.url,
    this.note,
    this.submitLabel,
    this.reloadOnSuccess = true,
    this.onSaved,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 24),
  });

  final String url;
  final String? note;
  final String? submitLabel;
  final bool reloadOnSuccess;
  final FutureOr<void> Function()? onSaved;
  final EdgeInsetsGeometry padding;

  @override
  State<SiteFormView> createState() => _SiteFormViewState();
}

class _SiteFormViewState extends State<SiteFormView> {
  final _controllers = <String, TextEditingController>{};
  final _selectValues = <String, String>{};
  final _switches = <String, bool>{};
  SiteFormPage? _form;
  String? _error;
  var _loading = true;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _disposeControllers();
    super.dispose();
  }

  void _disposeControllers() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _controllers.clear();
    _selectValues.clear();
    _switches.clear();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final form = await getIt<MasiroRepository>().loadSiteForm(widget.url);
      if (!mounted) {
        return;
      }
      if (form == null) {
        setState(() {
          _loading = false;
          _error = context.localizations().errorTip;
        });
        return;
      }
      _disposeControllers();
      for (final field in form.fields) {
        switch (field.type) {
          case 'text':
          case 'textarea':
            _controllers[field.key] = TextEditingController(text: field.value);
          case 'select':
            final hasValue = field.options.any(
              (option) => option.value == field.value,
            );
            _selectValues[field.key] = hasValue
                ? field.value
                : (field.options.isEmpty ? '' : field.options.first.value);
          case 'switch':
            _switches[field.key] = field.value == 'on';
        }
      }
      setState(() {
        _form = form;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = context.localizations().errorTip;
      });
    }
  }

  bool _isNumeric(SiteFormField field) {
    return const {
      'font_size',
      'letter_spacing',
      'line_height',
      'max_reply',
      'num',
      'price',
    }.contains(field.key);
  }

  Future<void> _submit() async {
    final form = _form;
    if (form == null || _saving) {
      return;
    }
    final localizations = context.localizations();
    final values = <String, String>{};
    for (final field in form.fields) {
      switch (field.type) {
        case 'text':
        case 'textarea':
          final value = _controllers[field.key]?.text.trim() ?? '';
          if (field.required && value.isEmpty) {
            setState(() {
              _error = localizations.siteFormRequired
                  .replaceAll('{field}', field.label);
            });
            return;
          }
          values[field.key] = value;
        case 'select':
          final value = _selectValues[field.key] ?? '';
          if (field.required && value.isEmpty) {
            setState(() {
              _error = localizations.siteFormRequired
                  .replaceAll('{field}', field.label);
            });
            return;
          }
          values[field.key] = value;
        case 'switch':
          values[field.key] = (_switches[field.key] ?? false) ? 'on' : 'off';
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await getIt<MasiroRepository>().submitSiteForm(
      form: form,
      values: values,
    );
    if (!mounted) {
      return;
    }
    if (!result.ok) {
      setState(() {
        _saving = false;
        final msg = result.msg;
        _error = (msg == null || msg.isEmpty || msg.contains('Exception'))
            ? localizations.operationFailed
            : msg;
      });
      return;
    }
    localizations.saved.toast();
    final onSaved = widget.onSaved;
    if (onSaved != null) {
      await onSaved();
      if (!mounted) {
        return;
      }
    }
    if (widget.reloadOnSuccess) {
      await _load();
    } else if (mounted) {
      setState(() => _saving = false);
    }
  }

  Widget _buildField(SiteFormField field, AppLocalizations localizations) {
    switch (field.type) {
      case 'switch':
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _switches[field.key] ?? false,
          title: Text(field.label),
          onChanged: _saving
              ? null
              : (value) => setState(() => _switches[field.key] = value),
        );
      case 'select':
        final options = field.options;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: field.label,
              border: const OutlineInputBorder(),
            ),
            child: options.isEmpty
                ? Text(localizations.siteFormNoOptions)
                : DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectValues[field.key],
                      isExpanded: true,
                      items: [
                        for (final option in options)
                          DropdownMenuItem(
                            value: option.value,
                            child: Text(
                              option.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) {
                              if (value == null) {
                                return;
                              }
                              setState(() => _selectValues[field.key] = value);
                            },
                    ),
                  ),
          ),
        );
      case 'textarea':
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: _controllers[field.key],
            enabled: !_saving,
            minLines: 4,
            maxLines: 8,
            maxLength: field.maxLength,
            decoration: InputDecoration(
              labelText: field.label,
              alignLabelWithHint: true,
              border: const OutlineInputBorder(),
            ),
          ),
        );
      default:
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: _controllers[field.key],
            enabled: !_saving,
            keyboardType: _isNumeric(field)
                ? TextInputType.number
                : TextInputType.text,
            maxLength: field.maxLength,
            decoration: InputDecoration(
              labelText: field.label,
              border: const OutlineInputBorder(),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _form == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error ?? localizations.errorTip),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => unawaited(_load()),
                child: Text(localizations.retry),
              ),
            ],
          ),
        ),
      );
    }
    final form = _form;
    if (form == null) {
      return Center(child: Text(localizations.errorTip));
    }
    return ListView(
      padding: widget.padding,
      children: [
        if (widget.note != null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              widget.note!,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        for (final field in form.fields) _buildField(field, localizations),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.submitLabel ?? localizations.save),
        ),
      ],
    );
  }
}

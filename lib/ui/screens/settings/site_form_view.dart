import 'dart:async';

import 'package:flutter/material.dart';
import 'package:masiro/data/network/site_form_parser.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/profile_image_picker.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/ui/screens/user/avatar_crop_screen.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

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

class _SiteFormViewState extends State<SiteFormView>
    with AutomaticKeepAliveClientMixin<SiteFormView> {
  final _controllers = <String, TextEditingController>{};
  final _selectValues = <String, String>{};
  final _switches = <String, bool>{};
  final _imageUrls = <String, String>{};
  SiteFormPage? _form;
  String? _error;
  var _loading = true;
  var _saving = false;
  var _uploading = false;
  var _dirty = false;
  var _accountId = 0;

  @override
  bool get wantKeepAlive => true;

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
    _imageUrls.clear();
  }

  Future<int> _currentAccountId() async {
    try {
      return (await getIt<UserRepository>().getCurrentUser())?.userId ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _load({bool useCache = true}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final accountId = await _currentAccountId();
    if (!mounted) {
      return;
    }
    _accountId = accountId;
    if (useCache && accountId > 0) {
      final cached = await getIt<MasiroRepository>().loadCachedSiteForm(
        url: widget.url,
        accountId: accountId,
      );
      if (!mounted) {
        return;
      }
      if (cached != null) {
        _applyForm(cached);
        unawaited(_refreshForm(accountId, silent: true));
        return;
      }
    }
    await _refreshForm(accountId, silent: false);
  }

  void _applyForm(SiteFormPage form) {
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
        case 'image':
          if (field.value.isNotEmpty) {
            _imageUrls[field.key] = field.value;
          }
      }
    }
    setState(() {
      _form = form;
      _loading = false;
      _error = null;
      _dirty = false;
    });
  }

  Future<void> _refreshForm(int accountId, {required bool silent}) async {
    try {
      final form = await getIt<MasiroRepository>().loadSiteForm(
        widget.url,
        accountId: accountId,
      );
      if (!mounted) {
        return;
      }
      if (form == null) {
        if (silent) {
          return;
        }
        setState(() {
          _loading = false;
          _error = context.localizations().errorTip;
        });
        return;
      }
      if (_dirty) {
        // 用户正在修改时只更新隐藏字段（如新的 CSRF），不覆盖输入。
        setState(() {
          _form = form;
          _loading = false;
          _error = null;
        });
        return;
      }
      _applyForm(form);
    } catch (_) {
      if (!mounted || silent) {
        return;
      }
      setState(() {
        _loading = false;
        _error = context.localizations().errorTip;
      });
    }
  }

  Future<void> _pickImage(SiteFormField field) async {
    final form = _form;
    if (form == null || _uploading || _saving) {
      return;
    }
    final bytes = await pickProfileImageBytes();
    if (bytes == null || !mounted) {
      return;
    }
    final cropped = await Navigator.of(context).push<CroppedAvatarImage>(
      MaterialPageRoute<CroppedAvatarImage>(
        builder: (_) => AvatarCropScreen(imageBytes: bytes),
      ),
    );
    if (cropped == null || !mounted) {
      return;
    }
    setState(() {
      _uploading = true;
      _error = null;
    });
    final result = await getIt<MasiroRepository>().uploadSiteImage(
      bytes: cropped.bytes,
      width: cropped.width,
      height: cropped.height,
      csrfToken: form.csrfToken,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _uploading = false;
      if (result.ok && result.url != null && result.url!.isNotEmpty) {
        _imageUrls[field.key] = result.url!;
        _dirty = true;
      } else {
        final msg = result.msg;
        _error = (msg == null || msg.isEmpty || msg.contains('Exception'))
            ? context.localizations().commentImageUploadFailed
            : msg;
      }
    });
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
    if (form == null || _saving || _uploading) {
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
              _error = '${field.label}: ${localizations.siteFormRequired}';
            });
            return;
          }
          values[field.key] = value;
        case 'select':
          final value = _selectValues[field.key] ?? '';
          if (field.required && value.isEmpty) {
            setState(() {
              _error = '${field.label}: ${localizations.siteFormRequired}';
            });
            return;
          }
          values[field.key] = value;
        case 'switch':
          values[field.key] = (_switches[field.key] ?? false) ? 'on' : 'off';
        case 'image':
          values[field.key] = _imageUrls[field.key] ?? '';
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final repository = getIt<MasiroRepository>();
    var result = await repository.submitSiteForm(
      form: form,
      values: values,
    );
    if (!result.ok && result.msg == 'csrf') {
      // 缓存表单里的 CSRF 可能已过期；换一张新表单重试，保留用户当前输入。
      try {
        final fresh = await repository.loadSiteForm(
          widget.url,
          accountId: _accountId,
        );
        if (fresh != null) {
          if (mounted) {
            setState(() {
              _form = fresh;
              _dirty = true;
            });
          }
          result = await repository.submitSiteForm(
            form: fresh,
            values: values,
          );
        }
      } catch (_) {
        // 重新拉取失败时按原错误展示。
      }
    }
    if (!mounted) {
      return;
    }
    if (!result.ok) {
      setState(() {
        _saving = false;
        final msg = result.msg;
        _error = (msg == null ||
                msg.isEmpty ||
                msg.contains('Exception') ||
                msg == 'csrf')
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
      _dirty = false;
      await _load(useCache: false);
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
              : (value) => setState(() {
                  _switches[field.key] = value;
                  _dirty = true;
                }),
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
                              setState(() {
                                _selectValues[field.key] = value;
                                _dirty = true;
                              });
                            },
                    ),
                  ),
          ),
        );
      case 'image':
        final url = _imageUrls[field.key] ?? '';
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                field.label,
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 6),
              if (url.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      height: 160,
                      width: double.infinity,
                      child: CachedImage(
                        url: url.startsWith('/') ? url.toUrl() : url,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: (_saving || _uploading)
                    ? null
                    : () => unawaited(_pickImage(field)),
                icon: _uploading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: AppLoadingIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.image_outlined),
                label: Text(localizations.commentImageUpload),
              ),
            ],
          ),
        );
      case 'textarea':
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: _controllers[field.key],
            enabled: !_saving,
            onChanged: (_) => _dirty = true,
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
            onChanged: (_) => _dirty = true,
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
    super.build(context);
    final localizations = context.localizations();
    if (_loading) {
      return const Center(child: AppLoadingIndicator());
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
                  child: AppLoadingIndicator(strokeWidth: 2),
                )
              : Text(widget.submitLabel ?? localizations.save),
        ),
      ],
    );
  }
}

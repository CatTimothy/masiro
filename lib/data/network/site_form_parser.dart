import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

/// 站点表单里的一个下拉选项。
class SiteFormOption {
  const SiteFormOption({required this.value, required this.label});

  final String value;
  final String label;
}

/// 站点表单字段。只保留可交互字段；隐藏字段放 [SiteFormPage.hiddenValues]。
class SiteFormField {
  const SiteFormField({
    required this.key,
    required this.label,
    required this.type,
    required this.value,
    this.options = const [],
    this.maxLength,
    this.required = false,
  });

  final String key;
  final String label;

  /// select / text / textarea / switch / image
  final String type;
  final String value;
  final List<SiteFormOption> options;
  final int? maxLength;
  final bool required;
}

/// 一个原生可渲染的站点表单。
class SiteFormPage {
  const SiteFormPage({
    required this.action,
    required this.fields,
    required this.hiddenValues,
    required this.csrfToken,
    this.title = '',
  });

  final String action;
  final List<SiteFormField> fields;
  final Map<String, String> hiddenValues;
  final String csrfToken;
  final String title;
}

String siteFormName(String name) => name.replaceAll(RegExp(r'\s+'), '');

String siteFormCleanLabel(String label) {
  var text = label.replaceAll(RegExp(r'\s+'), ' ').trim();
  text = text.replaceFirst(RegExp(r'\s*ON\s+OFF\s*$'), '');
  text = text.replaceAll(RegExp(r'\s*[:：]\s*$'), '');
  return text.trim();
}

String? parseSiteCsrfToken(String html) {
  final document = html_parser.parse(html);
  final meta = document.querySelector('meta[name="csrf-token"]');
  final metaValue = meta?.attributes['content']?.trim();
  if (metaValue != null && metaValue.isNotEmpty) {
    return metaValue;
  }
  final input = document.querySelector('input[name="_token"]');
  final value = input?.attributes['value']?.trim();
  return value == null || value.isEmpty ? null : value;
}

SiteFormPage? parseSiteFormPage(String html) {
  final document = html_parser.parse(html);
  Element? selected;
  var bestScore = -1;
  for (final form in document.querySelectorAll('form')) {
    final score = form
        .querySelectorAll('input, select, textarea')
        .where((element) => element.attributes['type'] != 'hidden')
        .length;
    if (score > bestScore) {
      bestScore = score;
      selected = form;
    }
  }
  if (selected == null || bestScore <= 0) {
    return null;
  }
  final action = (selected.attributes['action'] ?? '').trim();
  if (action.isEmpty) {
    return null;
  }
  final hidden = <String, String>{};
  for (final input in selected.querySelectorAll('input[type="hidden"]')) {
    final rawName = input.attributes['name'] ?? '';
    final name = siteFormName(rawName);
    if (name.isEmpty) {
      continue;
    }
    hidden[name] = input.attributes['value'] ?? '';
  }
  final fields = <SiteFormField>[];
  final used = <String>{};
  for (final group in selected.querySelectorAll('.form-group')) {
    final labelElement = group.querySelector('label');
    var label = siteFormCleanLabel(labelElement?.text ?? '');
    final imageInput = group.querySelector('input.cropper-val');
    if (imageInput != null) {
      final name = siteFormName(imageInput.attributes['name'] ?? '');
      if (name.isEmpty) {
        continue;
      }
      fields.add(
        SiteFormField(
          key: name,
          label: label.isEmpty ? name : label,
          type: 'image',
          value: imageInput.attributes['value'] ?? '',
        ),
      );
      used.add(name);
      hidden.remove(name);
      continue;
    }
    Element? control;
    String type = 'text';
    final select = group.querySelector('select');
    if (select != null) {
      control = select;
      type = 'select';
    } else {
      final textarea = group.querySelector('textarea');
      if (textarea != null) {
        control = textarea;
        type = 'textarea';
      } else {
        for (final input in group.querySelectorAll('input')) {
          final inputType = (input.attributes['type'] ?? 'text').toLowerCase();
          if (inputType == 'hidden') {
            continue;
          }
          if (inputType == 'file' || inputType == 'submit' ||
              inputType == 'button') {
            continue;
          }
          if (inputType == 'checkbox') {
            final hiddenInput = group.querySelector(
              'input[type="hidden"]',
            );
            if (hiddenInput == null) {
              continue;
            }
            final rawName = hiddenInput.attributes['name'] ?? '';
            final name = siteFormName(rawName);
            if (name.isEmpty) {
              continue;
            }
            final hiddenValue = (hiddenInput.attributes['value'] ?? 'off')
                .toLowerCase();
            final checked = input.attributes.containsKey('checked') ||
                hiddenValue == 'on';
            fields.add(
              SiteFormField(
                key: name,
                label: label.isEmpty ? name : label,
                type: 'switch',
                value: checked ? 'on' : 'off',
              ),
            );
            used.add(name);
            hidden.remove(name);
            control = null;
            break;
          }
          control = input;
          type = 'text';
          break;
        }
      }
    }
    if (control == null) {
      continue;
    }
    final rawName = control.attributes['name'] ?? control.attributes['id'] ?? '';
    final name = siteFormName(rawName);
    if (name.isEmpty || used.contains(name)) {
      continue;
    }
    if (label.isEmpty) {
      label = name;
    }
    if (type == 'select') {
      final options = <SiteFormOption>[];
      var current = '';
      for (final option in control.querySelectorAll('option')) {
        final value = (option.attributes['value'] ?? '').trim();
        final text = option.text.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (value.isEmpty && text.isEmpty) {
          continue;
        }
        options.add(SiteFormOption(value: value, label: text));
        if (option.attributes.containsKey('selected') || current.isEmpty) {
          current = value;
        }
      }
      fields.add(
        SiteFormField(
          key: name,
          label: label,
          type: 'select',
          value: current,
          options: options,
        ),
      );
    } else {
      final value = type == 'textarea'
          ? control.text
          : (control.attributes['value'] ?? '');
      final maxLength = int.tryParse(
        control.attributes['maxlength'] ??
            group.querySelector('textarea')?.attributes['maxlength'] ??
            '',
      );
      fields.add(
        SiteFormField(
          key: name,
          label: label,
          type: type,
          value: value,
          maxLength: maxLength,
          required: control.attributes.containsKey('required'),
        ),
      );
    }
    used.add(name);
    hidden.remove(name);
  }
  if (fields.isEmpty) {
    return null;
  }
  final title = (document.querySelector('.content-header h1')?.text ??
          document.querySelector('title')?.text ??
          '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return SiteFormPage(
    action: action,
    fields: fields,
    hiddenValues: hidden,
    csrfToken: parseSiteCsrfToken(html) ?? '',
    title: title,
  );
}

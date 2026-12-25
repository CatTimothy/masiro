import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

class SiteFilterField {
  const SiteFilterField({
    required this.name,
    required this.label,
    required this.value,
    required this.placeholder,
  });

  final String name;
  final String label;
  final String value;
  final String placeholder;
}

class SiteTableRow {
  const SiteTableRow({
    required this.cells,
    this.editPriceId,
    this.editPriceCsrf,
  });

  final Map<String, String> cells;
  final int? editPriceId;
  final String? editPriceCsrf;

  String get actionText => cells['操作'] ?? '';
}

class SiteTablePage {
  const SiteTablePage({
    required this.title,
    required this.headers,
    required this.rows,
    required this.filterAction,
    required this.filterFields,
    required this.createUrl,
    required this.csrfToken,
  });

  final String title;
  final List<String> headers;
  final List<SiteTableRow> rows;
  final String filterAction;
  final List<SiteFilterField> filterFields;
  final String createUrl;
  final String csrfToken;
}

SiteTablePage parseSiteTablePage(String html, {required String fallbackTitle}) {
  final document = html_parser.parse(html);
  final title = _clean(
    document.querySelector('.content-header h1')?.text ??
        document.querySelector('title')?.text ??
        fallbackTitle,
  ).replaceFirst('真白萌 |', '').trim();
  final csrf = document
          .querySelector('meta[name="csrf-token"]')
          ?.attributes['content'] ??
      document.querySelector('input[name="_token"]')?.attributes['value'] ??
      '';
  List<String> headers = const [];
  Element? table;
  for (final candidate in document.querySelectorAll('table')) {
    final headerCells = candidate.querySelectorAll('thead th');
    if (headerCells.length > headers.length) {
      headers = [
        for (final cell in headerCells) _clean(cell.text),
      ];
      table = candidate;
    }
  }
  final rows = <SiteTableRow>[];
  if (table != null) {
    for (final tr in table.querySelectorAll('tbody tr')) {
      final cells = tr.querySelectorAll('td');
      if (cells.isEmpty) {
        continue;
      }
      final rawTexts = [for (final cell in cells) _clean(cell.text)];
      if (rawTexts.every((text) => text.isEmpty) ||
          (cells.length == 1 && headers.length > 1)) {
        continue;
      }
      final map = <String, String>{};
      for (var i = 0; i < headers.length && i < cells.length; i++) {
        map[headers[i]] = _clean(cells[i].text);
      }
      int? editPriceId;
      String? editPriceCsrf;
      final priceButton = tr.querySelector('.edit-price');
      if (priceButton != null) {
        editPriceId = int.tryParse(priceButton.attributes['data-id'] ?? '');
        editPriceCsrf = priceButton.attributes['data-csrf'];
      }
      rows.add(
        SiteTableRow(
          cells: map,
          editPriceId: editPriceId,
          editPriceCsrf: editPriceCsrf,
        ),
      );
    }
  }
  String createUrl = '';
  for (final anchor in document.querySelectorAll('a.btn-success')) {
    if (anchor.text.contains('新增')) {
      createUrl = anchor.attributes['href'] ?? '';
      if (createUrl.isNotEmpty) {
        break;
      }
    }
  }
  final filterForm = _findFilterForm(document);
  final filterFields = <SiteFilterField>[];
  var filterAction = '';
  if (filterForm != null) {
    filterAction = filterForm.attributes['action'] ?? '';
    for (final input in filterForm.querySelectorAll('input')) {
      final type = (input.attributes['type'] ?? 'text').toLowerCase();
      final name = input.attributes['name'] ?? '';
      if (name.isEmpty ||
          type == 'hidden' ||
          type == 'submit' ||
          type == 'button' ||
          name == '_token') {
        continue;
      }
      Element? group = input.parent;
      while (group != null && !group.classes.contains('form-group')) {
        group = group.parent;
      }
      final label = _clean(
        group?.querySelector('label')?.text ??
            input.attributes['placeholder'] ??
            '',
      );
      filterFields.add(
        SiteFilterField(
          name: name,
          label: label,
          value: input.attributes['value'] ?? '',
          placeholder: input.attributes['placeholder'] ?? '',
        ),
      );
    }
  }
  return SiteTablePage(
    title: title.isEmpty ? fallbackTitle : title,
    headers: headers,
    rows: rows,
    filterAction: filterAction,
    filterFields: filterFields,
    createUrl: createUrl,
    csrfToken: csrf,
  );
}

Element? _findFilterForm(Document document) {
  for (final form in document.querySelectorAll('form')) {
    final method = (form.attributes['method'] ?? 'get').toLowerCase();
    if (method != 'get') {
      continue;
    }
    final inputs = form.querySelectorAll('input');
    if (inputs.isEmpty) {
      continue;
    }
    final names = inputs
        .map((input) => input.attributes['name'] ?? '')
        .where((name) => name.isNotEmpty);
    if (names.isEmpty) {
      continue;
    }
    return form;
  }
  return null;
}

String _clean(String value) =>
    value.replaceAll(RegExp(r'\s+'), ' ').trim();

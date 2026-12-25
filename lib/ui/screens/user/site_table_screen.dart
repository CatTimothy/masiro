import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/network/site_table_parser.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

/// 通用站点表格页：拍卖列表、申请列表等。
class SiteTableScreen extends StatefulWidget {
  const SiteTableScreen({
    super.key,
    required this.url,
    required this.title,
    this.createUrlOverride,
    this.enablePriceEdit = false,
  });

  final String url;
  final String title;
  final String? createUrlOverride;
  final bool enablePriceEdit;

  @override
  State<SiteTableScreen> createState() => _SiteTableScreenState();
}

class _SiteTableScreenState extends State<SiteTableScreen> {
  final _repository = getIt<MasiroRepository>();
  final _filterControllers = <String, TextEditingController>{};
  SiteTablePage? _page;
  String? _error;
  var _loading = true;
  var _busy = false;
  late String _currentUrl;

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.url;
    unawaited(_load());
  }

  @override
  void dispose() {
    for (final controller in _filterControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _repository.loadSiteTablePage(
        url: _currentUrl,
        fallbackTitle: widget.title,
      );
      if (!mounted) {
        return;
      }
      for (final field in page.filterFields) {
        _filterControllers.putIfAbsent(
          field.name,
          () => TextEditingController(text: field.value),
        );
        if (_filterControllers[field.name]!.text.isEmpty &&
            field.value.isNotEmpty) {
          _filterControllers[field.name]!.text = field.value;
        }
      }
      setState(() {
        _page = page;
        _loading = false;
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

  Future<void> _applyFilter() async {
    final page = _page;
    if (page == null) {
      return;
    }
    final base = page.filterAction.isNotEmpty ? page.filterAction : widget.url;
    final uri = Uri.tryParse(base);
    if (uri == null) {
      return;
    }
    final query = <String, String>{
      for (final entry in uri.queryParameters.entries) entry.key: entry.value,
    };
    for (final field in page.filterFields) {
      final value = _filterControllers[field.name]?.text.trim() ?? '';
      if (value.isEmpty) {
        query.remove(field.name);
      } else {
        query[field.name] = value;
      }
    }
    _currentUrl = uri.replace(queryParameters: query.isEmpty ? null : query)
        .toString();
    await _load();
  }

  Future<void> _openCreate() async {
    final page = _page;
    final url = widget.createUrlOverride ?? page?.createUrl ?? '';
    if (url.isEmpty) {
      return;
    }
    final changed = await context.push<bool>(
      RoutePath.siteForm,
      extra: {
        'url': url.startsWith('/') ? url.toUrl() : url,
        'title': '${context.localizations().add} ${widget.title}',
      },
    );
    if ((changed ?? false) && mounted) {
      await _load();
    }
  }

  Future<void> _editPrice(SiteTableRow row) async {
    final id = row.editPriceId;
    if (id == null || _busy) {
      return;
    }
    final controller = TextEditingController();
    final priceText = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.localizations().editPrice),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: context.localizations().price,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(context.localizations().cancel),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: Text(context.localizations().confirm),
          ),
        ],
      ),
    );
    controller.dispose();
    if (priceText == null || !mounted) {
      return;
    }
    final price = int.tryParse(priceText);
    if (price == null || price < 0) {
      context.localizations().operationFailed.toast();
      return;
    }
    setState(() => _busy = true);
    final result = await _repository.editAuctionPrice(
      id: id,
      price: price,
      csrfToken: row.editPriceCsrf ?? _page?.csrfToken ?? '',
    );
    if (!mounted) {
      return;
    }
    setState(() => _busy = false);
    if (result.ok) {
      context.localizations().saved.toast();
      await _load();
    } else {
      (result.msg ?? context.localizations().operationFailed).toast();
    }
  }

  Widget _buildFilterBar(
    SiteTablePage page,
    AppLocalizations localizations,
  ) {
    Widget fieldInput(SiteFilterField field) {
      return TextField(
        controller: _filterControllers[field.name],
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => unawaited(_applyFilter()),
        decoration: InputDecoration(
          labelText: field.label.isEmpty ? field.placeholder : field.label,
          isDense: true,
          prefixIcon: const Icon(Icons.search_rounded),
          border: const OutlineInputBorder(),
        ),
      );
    }

    Widget searchButton() => FilledButton(
          onPressed: () => unawaited(_applyFilter()),
          child: Text(localizations.search),
        );

    Widget resetButton() => OutlinedButton(
          onPressed: () {
            for (final field in page.filterFields) {
              _filterControllers[field.name]?.clear();
            }
            unawaited(_applyFilter());
          },
          child: Text(localizations.reset),
        );

    final fields = page.filterFields;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (fields.length == 1) {
          return Row(
            children: [
              Expanded(child: fieldInput(fields.single)),
              const SizedBox(width: 8),
              searchButton(),
              const SizedBox(width: 8),
              resetButton(),
            ],
          );
        }
        if (constraints.maxWidth >= 600) {
          return Row(
            children: [
              for (var i = 0; i < fields.length; i++) ...[
                Expanded(child: fieldInput(fields[i])),
                const SizedBox(width: 8),
              ],
              searchButton(),
              const SizedBox(width: 8),
              resetButton(),
            ],
          );
        }
        return Column(
          children: [
            for (final field in fields) ...[
              fieldInput(field),
              const SizedBox(height: 8),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                searchButton(),
                const SizedBox(width: 8),
                resetButton(),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildCard(SiteTableRow row, SiteTablePage page) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final header in page.headers)
              if (header != '操作' && (row.cells[header] ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 92,
                        child: Text(
                          header,
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                      ),
                      Expanded(child: Text(row.cells[header] ?? '')),
                    ],
                  ),
                ),
            if (widget.enablePriceEdit && row.editPriceId != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _busy ? null : () => unawaited(_editPrice(row)),
                  child: Text(context.localizations().editPrice),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final page = _page;
    final createUrl = widget.createUrlOverride ?? page?.createUrl ?? '';
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (createUrl.isNotEmpty)
            IconButton(
              tooltip: localizations.add,
              onPressed: _openCreate,
              icon: const Icon(Icons.add_rounded),
            ),
          IconButton(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading && page == null
            ? const Center(child: AppLoadingIndicator())
            : page == null
                ? Center(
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
                  )
                : Column(
                    children: [
                      if (page.filterFields.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                          child: _buildFilterBar(
                            page,
                            localizations,
                          ),
                        ),
                      Expanded(
                        child: page.rows.isEmpty
                            ? Center(child: Text(localizations.noRecords))
                            : ListView(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  8,
                                  12,
                                  24,
                                ),
                                children: [
                                  for (final row in page.rows)
                                    _buildCard(row, page),
                                ],
                              ),
                      ),
                    ],
                  ),
      ),
    );
  }
}

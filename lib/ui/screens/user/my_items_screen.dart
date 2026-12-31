import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:masiro/data/network/my_items_parser.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

class MyItemsScreen extends StatefulWidget {
  const MyItemsScreen({super.key});

  @override
  State<MyItemsScreen> createState() => _MyItemsScreenState();
}

class _MyItemsScreenState extends State<MyItemsScreen> {
  final _repository = getIt<MasiroRepository>();
  MyItemsPage? _page;
  String? _error;
  var _loading = true;
  var _using = false;
  var _sort = '0';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _repository.loadMyItemsPage();
      if (!mounted) {
        return;
      }
      setState(() {
        _page = page;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = context.localizations().errorTip;
      });
    }
  }

  List<MyItem> _sortedItems(MyItemsPage page, int tabIndex) {
    final items = page.items.where((item) => item.tabIndex == tabIndex).toList();
    int compare(MyItem a, MyItem b) {
      switch (_sort) {
        case '1':
          return a.id.compareTo(b.id);
        case '2':
          return a.type.compareTo(b.type);
        case '3':
          return b.quantity.compareTo(a.quantity);
        case '4':
          return a.quantity.compareTo(b.quantity);
        case '5':
          return b.rarity.compareTo(a.rarity);
        case '6':
          return a.rarity.compareTo(b.rarity);
        default:
          return b.id.compareTo(a.id);
      }
    }

    items.sort(compare);
    return items;
  }

  Future<String?> _promptText({
    required String title,
    required String label,
    bool multiline = false,
  }) async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: multiline ? 4 : 1,
          maxLength: multiline ? 140 : null,
          decoration: InputDecoration(labelText: label),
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
    return value;
  }

  Future<(String?, String?)> _promptAnnouncement() async {
    final userIdController = TextEditingController();
    final noticeController = TextEditingController();
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('小喇叭'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: userIdController,
              autofocus: true,
              decoration: const InputDecoration(labelText: '用户 ID'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: noticeController,
              maxLines: 4,
              maxLength: 140,
              decoration: const InputDecoration(labelText: '消息内容'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(context.localizations().cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(
              (userIdController.text.trim(), noticeController.text.trim()),
            ),
            child: Text(context.localizations().confirm),
          ),
        ],
      ),
    );
    userIdController.dispose();
    noticeController.dispose();
    return result ?? (null, null);
  }

  Future<void> _useItem(MyItem item) async {
    if (_using || _page == null) {
      return;
    }
    var name = '';
    var objId = '';
    var notice = '';
    switch (item.type) {
      case 3:
        name = await _promptText(title: '改名', label: '新名称') ?? '';
        if (name.isEmpty || !mounted) {
          return;
        }
      case 7:
      case 8:
      case 12:
      case 13:
        objId = await _promptText(title: '诅咒对象用户ID', label: '用户 ID') ?? '';
        if (objId.isEmpty || !mounted) {
          return;
        }
      case 11:
        objId = await _promptText(title: '购买小说ID', label: '小说 ID') ?? '';
        if (objId.isEmpty || !mounted) {
          return;
        }
      case 14:
        final values = await _promptAnnouncement();
        objId = values.$1 ?? '';
        notice = values.$2 ?? '';
        if (objId.isEmpty || notice.isEmpty || !mounted) {
          return;
        }
      case 15:
        objId = await _promptText(title: '神秘的礼物箱', label: '用户 ID') ?? '';
        if (objId.isEmpty || !mounted) {
          return;
        }
    }
    setState(() => _using = true);
    final result = await _repository.useItem(
      id: item.id,
      type: item.type,
      csrfToken: _page!.csrfToken,
      name: name,
      objId: objId,
      notice: notice,
    );
    if (!mounted) {
      return;
    }
    setState(() => _using = false);
    if (!result.ok) {
      final msg = result.msg;
      (msg == null || msg.isEmpty || msg.contains('Exception'))
          ? context.localizations().operationFailed.toast()
          : msg.toast();
      return;
    }
    final page = _page!;
    final items = [...page.items];
    final index = items.indexWhere((entry) => entry.id == item.id);
    if (index >= 0) {
      final remaining = result.num;
      if (remaining != null && remaining > 0) {
        items[index] = items[index].copyWith(quantity: remaining);
      } else {
        items.removeAt(index);
      }
    }
    setState(() {
      _page = MyItemsPage(
        csrfToken: page.csrfToken,
        tabs: page.tabs,
        items: items,
        sortOptions: page.sortOptions,
      );
    });
    final msg = result.msg;
    if (msg != null && msg.isNotEmpty) {
      msg.toast();
    }
    final html = result.html;
    if (item.type == 15 && html != null && html.isNotEmpty && mounted) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('神秘的礼物箱'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 400),
            child: SingleChildScrollView(child: HtmlWidget(html)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(context.localizations().confirm),
            ),
          ],
        ),
      );
    }
  }

  Widget _buildItemCard(MyItem item, AppLocalizations localizations) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text('RARITY ${item.rarity}'),
              ],
            ),
            const SizedBox(height: 6),
            Text(item.description),
            const SizedBox(height: 10),
            Row(
              children: [
                Text('${localizations.myItemsQuantity}: ${item.quantity}'),
                const Spacer(),
                if (item.canUse)
                  FilledButton(
                    onPressed: _using ? null : () => unawaited(_useItem(item)),
                    child: Text(localizations.useAll),
                  ),
              ],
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
    return DefaultTabController(
      animationDuration: tabAnimationDuration(context),
      length: page?.tabs.length ?? 1,
      child: Scaffold(
        appBar: AppBar(
          title: Text(localizations.myItems),
          actions: [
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
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                          child: Row(
                            children: [
                              Text(localizations.myItemsSort),
                              const SizedBox(width: 8),
                              DropdownButton<String>(
                                value: page.sortOptions.any(
                                  (option) => option.value == _sort,
                                )
                                    ? _sort
                                    : null,
                                items: [
                                  for (final option in page.sortOptions)
                                    DropdownMenuItem(
                                      value: option.value,
                                      child: Text(option.label),
                                    ),
                                ],
                                onChanged: (value) {
                                  if (value != null) {
                                    setState(() => _sort = value);
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                        TabBar(
                          tabs: [
                            for (final tab in page.tabs) Tab(text: tab),
                          ],
                        ),
                        Expanded(
                          child: TabBarView(
                            children: [
                              for (var i = 0; i < page.tabs.length; i++)
                                _sortedItems(page, i).isEmpty
                                    ? Center(
                                        child: Text(localizations.noItems),
                                      )
                                    : ListView(
                                        padding: const EdgeInsets.fromLTRB(
                                          12,
                                          8,
                                          12,
                                          24,
                                        ),
                                        children: [
                                          for (final item in _sortedItems(
                                            page,
                                            i,
                                          ))
                                            _buildItemCard(item, localizations),
                                        ],
                                      ),
                            ],
                          ),
                        ),
                      ],
                    ),
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:masiro/data/network/my_style_parser.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

class MyStyleScreen extends StatefulWidget {
  const MyStyleScreen({super.key});

  @override
  State<MyStyleScreen> createState() => _MyStyleScreenState();
}

class _MyStyleScreenState extends State<MyStyleScreen> {
  final _repository = getIt<MasiroRepository>();
  MyStylesPage? _page;
  var _loading = true;
  var _busy = false;
  String? _error;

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
      final page = await _repository.loadMyStylesPage();
      if (!mounted) {
        return;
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

  Future<void> _toggleStyle(MyStyleItem item, bool value) async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    final ok = await _repository.chooseStyle(
      id: item.id,
      type: value ? 1 : 2,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      if (!ok) {
        return;
      }
      final page = _page;
      if (page == null) {
        return;
      }
      _page = MyStylesPage(
        tabs: page.tabs,
        styles: [
          for (final style in page.styles)
            MyStyleItem(
              id: style.id,
              styleType: style.styleType,
              active: style.id == item.id
                  ? value
                  : value && style.tabIndex == item.tabIndex
                      ? false
                      : style.active,
              name: style.name,
              imageUrl: style.imageUrl,
              tabIndex: style.tabIndex,
            ),
        ],
      );
    });
    if (!ok) {
      context.localizations().operationFailed.toast();
    }
  }

  Widget _buildStyleCard(MyStyleItem style, AppLocalizations localizations) {
    final imageUrl = style.imageUrl.isEmpty
        ? ''
        : (style.imageUrl.startsWith('/') ? style.imageUrl.toUrl() : style.imageUrl);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (imageUrl.isEmpty)
            Container(
              height: 140,
              width: double.infinity,
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: const Center(child: Icon(Icons.palette_outlined)),
            )
          else
            SizedBox(
              width: double.infinity,
              height: 140,
              child: CachedImage(
                url: imageUrl,
                fit: BoxFit.cover,
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    style.name.isEmpty ? '${localizations.myStyles} ${style.id}' : style.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Switch(
                  value: style.active,
                  onChanged: _busy
                      ? null
                      : (value) => unawaited(_toggleStyle(style, value)),
                ),
              ],
            ),
          ),
        ],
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
          title: Text(localizations.myStyles),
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
                        TabBar(
                          isScrollable: true,
                          tabAlignment: TabAlignment.start,
                          tabs: [
                            for (final tab in page.tabs) Tab(text: tab),
                          ],
                        ),
                        Expanded(
                          child: TabBarView(
                            children: [
                              for (var i = 0; i < page.tabs.length; i++)
                                _buildTab(page, i, localizations),
                            ],
                          ),
                        ),
                      ],
                    ),
        ),
      ),
    );
  }

  Widget _buildTab(
    MyStylesPage page,
    int tabIndex,
    AppLocalizations localizations,
  ) {
    final styles = page.styles
        .where((style) => style.tabIndex == tabIndex)
        .toList();
    if (styles.isEmpty) {
      return Center(child: Text(localizations.noStyles));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        for (final style in styles) _buildStyleCard(style, localizations),
      ],
    );
  }
}

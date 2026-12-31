import 'dart:async';

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/network/ranking_parser.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/ranking_category.dart';
import 'package:masiro/data/repository/novel_blacklist_store.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/masiro_content_link.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

/// 排行榜原生页面。
class RankingScreen extends StatefulWidget {
  const RankingScreen({
    super.key,
    required this.category,
    this.initialTab,
  });

  final RankingCategory category;
  final String? initialTab;

  @override
  State<RankingScreen> createState() => _RankingScreenState();
}

class _RankingScreenState extends State<RankingScreen>
    with TickerProviderStateMixin {
  RankingPage? _page;
  Object? _error;
  bool _loading = true;
  TabController? _tabController;
  int _tabIndex = 0;
  bool _selectInitialTab = true;

  @override
  void initState() {
    super.initState();
    NovelBlacklistStore.instance.addListener(_onBlacklistChanged);
    unawaited(NovelBlacklistStore.instance.ensureLoaded());
    unawaited(_load());
  }

  @override
  void dispose() {
    NovelBlacklistStore.instance.removeListener(_onBlacklistChanged);
    _tabController?.dispose();
    super.dispose();
  }

  void _onBlacklistChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _load() async {
    try {
      final page = await getIt<MasiroRepository>().getRankingPage(
        widget.category,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _page = page;
        _error = null;
        _loading = false;
        if (_selectInitialTab) {
          _selectInitialTab = false;
          final wanted = widget.initialTab;
          if (wanted != null && wanted.isNotEmpty) {
            final index = page.tabs.indexWhere((tab) => tab.title == wanted);
            if (index >= 0) {
              _tabIndex = index;
            }
          }
        }
      });
      _syncTabController(page);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _syncTabController(RankingPage page) {
    final old = _tabController;
    if (old != null && old.length == page.tabs.length) {
      return;
    }
    old?.dispose();
    final controller = TabController(
      animationDuration: tabAnimationDuration(context),
      length: page.tabs.length,
      initialIndex: _tabIndex.clamp(0, page.tabs.length - 1),
      vsync: this,
    );
    controller.addListener(() {
      if (controller.indexIsChanging) {
        return;
      }
      if (controller.index != _tabIndex) {
        setState(() => _tabIndex = controller.index);
      }
    });
    _tabController = controller;
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final controller = _tabController;
    return Scaffold(
      appBar: AppBar(title: Text(widget.category.label)),
      body: SafeArea(
        top: false,
        child: _loading
            ? const Center(child: AppLoadingIndicator())
            : page == null || controller == null
                ? _ErrorView(
                    message: _error?.toString() ?? '排行榜加载失败',
                    onRetry: () {
                      setState(() {
                        _loading = true;
                        _error = null;
                      });
                      unawaited(_load());
                    },
                  )
                : Column(
                    children: [
                      TabBar(
                        controller: controller,
                        isScrollable: true,
                        tabAlignment: TabAlignment.start,
                        dividerColor: Colors.transparent,
                        tabs: [
                          for (final tab in page.tabs) Tab(text: tab.title),
                        ],
                      ),
                      Expanded(
                        child: TabBarView(
                          controller: controller,
                          children: [
                            for (final tab in page.tabs)
                              _RankingTabView(
                                key: PageStorageKey<String>(
                                  'ranking-${widget.category.name}-${tab.title}',
                                ),
                                tab: tab,
                                onRefresh: _load,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _RankingTabView extends StatelessWidget {
  const _RankingTabView({
    super.key,
    required this.tab,
    required this.onRefresh,
  });

  final RankingTab tab;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final sections = <RankingSection>[];
    for (final section in tab.sections) {
      final entries = section.entries
          .where((entry) => !_isBlockedNovelHref(entry.href))
          .toList();
      if (entries.isNotEmpty) {
        sections.add(
          RankingSection(
            title: section.title,
            note: section.note,
            entries: entries,
          ),
        );
      }
    }
    if (sections.isEmpty) {
      return EasyRefresh(
        header: classicHeader(context),
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(
              height: 280,
              child: Center(child: Text('暂无排行数据')),
            ),
          ],
        ),
      );
    }
    return EasyRefresh(
      header: classicHeader(context),
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
        children: [
          if (tab.note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(
                tab.note,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          for (final section in sections)
            _RankingSectionCard(section: section),
        ],
      ),
    );
  }
}

class _RankingSectionCard extends StatelessWidget {
  const _RankingSectionCard({required this.section});

  final RankingSection section;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.hardEdge,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
            child: Text(
              section.title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Divider(height: 1),
          for (var i = 0; i < section.entries.length; i++) ...[
            _RankingRow(entry: section.entries[i]),
            if (i < section.entries.length - 1) const Divider(height: 1),
          ],
        ],
      ),
    );
  }
}

class _RankingRow extends StatelessWidget {
  const _RankingRow({required this.entry});

  final RankingEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: () => _openTarget(context, entry.href),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                entry.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium,
              ),
            ),
            if (entry.metricLabel.isNotEmpty) ...[
              const SizedBox(width: 10),
              Text(
                '${entry.metricLabel}:${entry.metricValue}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

bool _isBlockedNovelHref(String href) {
  final uri = Uri.tryParse(href);
  if (uri == null) {
    return false;
  }
  final id = int.tryParse(
    uri.queryParameters['novel_id'] ?? uri.queryParameters['novelId'] ?? '',
  );
  return id != null && NovelBlacklistStore.instance.contains(id);
}

void _openTarget(BuildContext context, String href) {
  final uri = Uri.tryParse(href);
  if (uri == null) {
    return;
  }
  final query = uri.queryParameters;
  final novelId = int.tryParse(
    query['novel_id'] ?? query['novelId'] ?? '',
  );
  if (novelId != null && novelId > 0) {
    context.push(RoutePath.novel, extra: {'novelId': novelId});
    return;
  }
  final forumId = int.tryParse(query['forum_id'] ?? query['forumId'] ?? '');
  if (forumId != null && forumId > 0) {
    context.push(RoutePath.forumDetail, extra: {'forumId': forumId});
    return;
  }
  final userId = int.tryParse(query['user_id'] ?? query['userId'] ?? '');
  if (userId != null && userId > 0) {
    context.push('${RoutePath.userCenter}?user_id=$userId');
    return;
  }
  unawaited(openMasiroContentLink(context, href));
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}

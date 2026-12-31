import 'dart:async';

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/bloc/global/user/user_state.dart';
import 'package:masiro/data/repository/history_repository.dart';
import 'package:masiro/data/repository/novel_blacklist_store.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/masiro_content_link.dart';
import 'package:masiro/misc/masiro_link_target.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

/// 本地历史：打开记录（小说/公告/帖子）与阅读记录。
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, this.initialTab = 0, this.forumOnly = false});

  /// 0=打开记录，1=阅读记录。
  final int initialTab;

  /// 只显示打开过的论坛和帖子（从论坛收藏进入）。
  final bool forumOnly;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen>
    with SingleTickerProviderStateMixin, RouteAware {
  final _history = HistoryRepository();
  late final TabController _tabController;
  bool _loading = true;
  bool _failed = false;
  bool _fetching = false;
  bool _reloadQueued = false;
  ModalRoute<void>? _route;
  int _userId = defaultUserId;
  List<OpenHistoryEntry> _openEntries = <OpenHistoryEntry>[];
  List<ReadingHistoryEntry> _readingEntries = <ReadingHistoryEntry>[];
  List<ReadingHistoryEntry> _playbackEntries = <ReadingHistoryEntry>[];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      animationDuration: tabAnimationDuration(context),
      length: 3,
      vsync: this,
      initialIndex: widget.forumOnly ? 0 : widget.initialTab.clamp(0, 2),
    )
      ..addListener(() {
        if (!_tabController.indexIsChanging && mounted) {
          setState(() {});
        }
      });
    NovelBlacklistStore.instance.addListener(_onBlacklistChanged);
    unawaited(NovelBlacklistStore.instance.ensureLoaded());
    unawaited(_load());
  }

  void _onBlacklistChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  List<OpenHistoryEntry> get _visibleOpenEntries => _openEntries
      .where(
        (entry) => widget.forumOnly
            ? entry.kind == OpenHistoryKind.forum ||
                entry.kind == OpenHistoryKind.post
            : entry.kind != OpenHistoryKind.novel ||
                entry.novelId == null ||
                !NovelBlacklistStore.instance.contains(entry.novelId!),
      )
      .toList();

  List<ReadingHistoryEntry> get _visibleReadingEntries => _readingEntries
      .where(
        (entry) => !NovelBlacklistStore.instance.contains(entry.novelId),
      )
      .toList();

  List<ReadingHistoryEntry> get _visiblePlaybackEntries => _playbackEntries
      .where(
        (entry) => !NovelBlacklistStore.instance.contains(entry.novelId),
      )
      .toList();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of<void>(context);
    if (route == _route) {
      return;
    }
    if (_route != null) {
      appRouteObserver.unsubscribe(this);
    }
    _route = route;
    if (route != null) {
      appRouteObserver.subscribe(this, route);
    }
  }

  @override
  void didPopNext() {
    unawaited(_load(showLoading: false));
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    NovelBlacklistStore.instance.removeListener(_onBlacklistChanged);
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load({
    bool showLoading = true,
    bool force = false,
  }) async {
    if (_fetching) {
      if (force) {
        _reloadQueued = true;
      }
      return;
    }
    _fetching = true;
    if (showLoading) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      final user = await getIt<UserRepository>().getCurrentUser();
      final userId = user?.userId ?? defaultUserId;
      final openEntries = await _history.loadOpenHistory(userId);
      final readingEntries = await _history.loadReadingHistory(userId);
      final playbackEntries = await _history.loadPlaybackHistory(userId);
      if (!mounted) {
        return;
      }
      final currentUserId =
          (await getIt<UserRepository>().getCurrentUser())?.userId ??
              defaultUserId;
      if (currentUserId != userId) {
        _reloadQueued = true;
        return;
      }
      setState(() {
        _userId = userId;
        _openEntries = openEntries;
        _readingEntries = readingEntries;
        _playbackEntries = playbackEntries;
        _loading = false;
        _failed = false;
      });
    } catch (error) {
      if (getIt.isRegistered<Logger>()) {
        getIt<Logger>().w('load history failed: $error');
      }
      if (mounted &&
          (showLoading ||
              _openEntries.isEmpty &&
                  _readingEntries.isEmpty &&
                  _playbackEntries.isEmpty)) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    } finally {
      _fetching = false;
      if (_reloadQueued && mounted) {
        _reloadQueued = false;
        unawaited(_load(showLoading: false));
      }
    }
  }

  Future<void> _refresh() => _load(showLoading: false);

  Future<void> _clearCurrentTab() async {
    if (_loading || _failed) {
      return;
    }
    if (widget.forumOnly) {
      // 只清掉这里看得到的论坛/帖子记录，其余打开记录保留。
      for (final entry in _visibleOpenEntries) {
        await _removeOpen(entry);
      }
    } else if (_tabController.index == 0) {
      await _history.clearOpenHistory(_userId);
      if (!mounted) {
        return;
      }
      setState(() => _openEntries = <OpenHistoryEntry>[]);
    } else if (_tabController.index == 1) {
      await _history.clearReadingHistory(_userId);
      if (!mounted) {
        return;
      }
      setState(() => _readingEntries = <ReadingHistoryEntry>[]);
    } else {
      await _history.clearPlaybackHistory(_userId);
      if (!mounted) {
        return;
      }
      setState(() => _playbackEntries = <ReadingHistoryEntry>[]);
    }
  }

  Future<void> _removeOpen(OpenHistoryEntry entry) async {
    await _history.removeOpenHistory(_userId, entry.storageKey);
    if (!mounted) {
      return;
    }
    setState(() {
      _openEntries = _openEntries
          .where((item) => item.storageKey != entry.storageKey)
          .toList();
    });
  }

  Future<void> _removeReading(ReadingHistoryEntry entry) async {
    await _history.removeReadingHistory(_userId, entry.novelId);
    if (!mounted) {
      return;
    }
    setState(() {
      _readingEntries = _readingEntries
          .where((item) => item.novelId != entry.novelId)
          .toList();
    });
  }

  Future<void> _removePlayback(ReadingHistoryEntry entry) async {
    await _history.removePlaybackHistory(_userId, entry.novelId);
    if (!mounted) {
      return;
    }
    setState(() {
      _playbackEntries = _playbackEntries
          .where((item) => item.novelId != entry.novelId)
          .toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final hasCurrentItems = _tabController.index == 0
        ? _visibleOpenEntries.isNotEmpty
        : _tabController.index == 1
            ? _visibleReadingEntries.isNotEmpty
            : _visiblePlaybackEntries.isNotEmpty;
    return BlocListener<UserBloc, UserState>(
      listenWhen: (previous, current) =>
          previous.currentUser?.userId != current.currentUser?.userId,
      listener: (context, _) {
        unawaited(_load(showLoading: false, force: true));
      },
      child: Scaffold(
      appBar: AppBar(
        title: Text(localizations.history),
        actions: [
          IconButton(
            tooltip: localizations.refresh,
            onPressed: _fetching ? null : _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
          if (!_loading && !_failed && hasCurrentItems)
            IconButton(
              tooltip: localizations.clearHistory,
              onPressed: _clearCurrentTab,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: Column(
        children: [
          if (!widget.forumOnly)
            TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              dividerColor: Colors.transparent,
              tabs: [
                Tab(text: localizations.historyOpenRecords),
                Tab(text: localizations.historyReadingRecords),
                const Tab(text: '播放记录'),
              ],
            ),
          Expanded(
            child: _loading
                ? const Center(child: AppLoadingIndicator())
                : _failed
                    ? _buildError(context)
                    : widget.forumOnly
                        ? _buildOpenList(context)
                        : TabBarView(
                            controller: _tabController,
                            children: [
                              _buildOpenList(context),
                              _buildReadingList(context),
                              _buildPlaybackList(context),
                            ],
                          ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildError(BuildContext context) {
    final localizations = context.localizations();
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(localizations.errorUnknown),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => unawaited(_load()),
            child: Text(localizations.webDavRetry),
          ),
        ],
      ),
    );
  }

  Widget _buildOpenList(BuildContext context) {
    final localizations = context.localizations();
    final entries = _visibleOpenEntries;
    return EasyRefresh(
      header: classicHeader(context),
      onRefresh: _refresh,
      child: entries.isEmpty
          ? _emptyList(localizations.historyNoOpenRecords)
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(12),
              itemCount: entries.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final entry = entries[index];
                return _buildOpenCard(context, entry);
              },
            ),
    );
  }

  Widget _buildOpenCard(BuildContext context, OpenHistoryEntry entry) {
    final localizations = context.localizations();
    final theme = Theme.of(context);
    final kindLabel = switch (entry.kind) {
      OpenHistoryKind.novel => localizations.historyKindNovel,
      OpenHistoryKind.post => localizations.historyKindPost,
      OpenHistoryKind.web => localizations.historyKindWeb,
      OpenHistoryKind.announcement => localizations.historyKindAnnouncement,
      OpenHistoryKind.forum => localizations.historyKindForum,
    };
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          if (entry.kind == OpenHistoryKind.forum) {
            final forumId = entry.forumId ?? int.tryParse(entry.id);
            if (forumId != null && forumId > 0) {
              context.push(
                RoutePath.forumDetail,
                extra: {'forumId': forumId},
              );
              return;
            }
          }
          if (entry.kind == OpenHistoryKind.post) {
            final postId = entry.postId ?? int.tryParse(entry.id);
            if (postId != null && postId > 0) {
              context.push(
                RoutePath.forumPost,
                extra: {'postId': postId},
              );
              return;
            }
          }
          if (entry.kind == OpenHistoryKind.announcement) {
            final announcementId =
                entry.announcementId ?? int.tryParse(entry.id);
            if (announcementId != null && announcementId > 0) {
              context.push(
                RoutePath.announcement,
                extra: {'announcementId': announcementId},
              );
              return;
            }
          }
          if (entry.kind == OpenHistoryKind.novel) {
            final novelId = entry.novelId;
            if (novelId == null) {
              return;
            }
            context.push(
              RoutePath.novel,
              extra: {'novelId': novelId},
            );
          } else if (masiroLinkTargetFromUrl(entry.url) != null ||
              chapterIdFromUrl(entry.url) != null) {
            unawaited(openMasiroContentLink(context, entry.url));
          } else if (entry.url.isNotEmpty) {
            context.push(
              RoutePath.webView,
              extra: {
                'url': entry.url,
                'title': entry.title,
              },
            );
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            height: 96,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildCover(
                  context,
                  url: entry.coverUrl,
                  kind: entry.kind,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              entry.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          _buildDeleteButton(
                            context,
                            onPressed: () => _removeOpen(entry),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          _buildKindBadge(context, kindLabel),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _formatTime(context, entry.openedAt),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                      if (entry.subtitle.isNotEmpty) ...[
                        const Spacer(),
                        Text(
                          entry.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildReadingList(BuildContext context) {
    final localizations = context.localizations();
    final entries = _visibleReadingEntries;
    return EasyRefresh(
      header: classicHeader(context),
      onRefresh: _refresh,
      child: entries.isEmpty
          ? _emptyList(localizations.historyNoReadingRecords)
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(12),
              itemCount: entries.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final entry = entries[index];
                return _buildReadingCard(context, entry);
              },
            ),
    );
  }

  Widget _buildPlaybackList(BuildContext context) {
    final entries = _visiblePlaybackEntries;
    return EasyRefresh(
      header: classicHeader(context),
      onRefresh: _refresh,
      child: entries.isEmpty
          ? _emptyList('暂无播放记录')
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(12),
              itemCount: entries.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final entry = entries[index];
                return _buildReadingCard(context, entry, playback: true);
              },
            ),
    );
  }

  Widget _emptyList(String text) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(
          height: 240,
          child: Center(child: Text(text)),
        ),
      ],
    );
  }

  Widget _buildReadingCard(
    BuildContext context,
    ReadingHistoryEntry entry, {
    bool playback = false,
  }) {
    final localizations = context.localizations();
    final theme = Theme.of(context);
    final title = entry.novelTitle.trim().isEmpty
        ? localizations.historyUntitledNovel(entry.novelId)
        : entry.novelTitle;
    final progress = entry.progress.clamp(0.0, 1.0).toDouble();
    final pageText = entry.pageCount > 0 && entry.page > 0
        ? localizations.historyPageOf(entry.page, entry.pageCount)
        : localizations.historyScrollProgress((progress * 100).round());
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          context.push(
            RoutePath.reader,
            extra: {
              'novelId': entry.novelId,
              'chapterId': entry.chapterId,
              'novelTitle': title,
              'coverUrl': entry.coverUrl,
              if (playback && entry.page > 0)
                'ttsPageIndex': entry.page - 1,
              if (playback) 'ttsResume': true,
            },
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            height: 96,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildCover(
                  context,
                  url: entry.coverUrl,
                  kind: OpenHistoryKind.novel,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          _buildDeleteButton(
                            context,
                            onPressed: () => playback
                                ? _removePlayback(entry)
                                : _removeReading(entry),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        entry.chapterTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              pageText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCover(
    BuildContext context, {
    required String url,
    required OpenHistoryKind kind,
  }) {
    final theme = Theme.of(context);
    final icon = switch (kind) {
      OpenHistoryKind.novel => Icons.menu_book_rounded,
      OpenHistoryKind.post => Icons.forum_rounded,
      OpenHistoryKind.web => Icons.language_rounded,
      OpenHistoryKind.announcement => Icons.campaign_rounded,
      OpenHistoryKind.forum => Icons.forum_rounded,
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        width: 72,
        child: url.isEmpty
            ? ColoredBox(
                color: theme.colorScheme.surfaceContainerHighest,
                child: Icon(
                  icon,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            : CachedImage(
                url: url,
                fit: BoxFit.cover,
              ),
      ),
    );
  }

  Widget _buildKindBadge(BuildContext context, String label) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSecondaryContainer,
          ),
        ),
      ),
    );
  }

  Widget _buildDeleteButton(
    BuildContext context, {
    required VoidCallback onPressed,
  }) {
    return IconButton(
      tooltip: context.localizations().deleteLogs,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
      padding: EdgeInsets.zero,
      iconSize: 18,
      onPressed: onPressed,
      icon: const Icon(Icons.delete_outline_rounded),
    );
  }

  String _formatTime(BuildContext context, DateTime time) {
    final localizations = MaterialLocalizations.of(context);
    final date = localizations.formatShortDate(time);
    final timeOfDay = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(time),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return '$date $timeOfDay';
  }
}

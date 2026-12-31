import 'dart:async';

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/notice_center.dart';
import 'package:masiro/data/repository/notice_center_cache_store.dart';
import 'package:masiro/data/repository/notice_unread_store.dart';
import 'package:masiro/data/repository/novel_blacklist_store.dart';
import 'package:masiro/data/repository/novel_notice_store.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/image_cache.dart';
import 'package:masiro/misc/masiro_content_link.dart';
import 'package:masiro/misc/masiro_link_target.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/time_ago.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

bool _isChinese(BuildContext context) =>
    Localizations.localeOf(context).languageCode.startsWith('zh');

String _localized(
  BuildContext context, {
  required String zh,
  required String en,
}) =>
    _isChinese(context) ? zh : en;

/// 消息中心：小说更新 / 系统消息 / 回复。
class NoticeCenterScreen extends StatefulWidget {
  const NoticeCenterScreen({
    super.key,
    this.initialTab = NoticeTab.novelUpdate,
  });

  final NoticeTab initialTab;

  @override
  State<NoticeCenterScreen> createState() => _NoticeCenterScreenState();
}

class _NoticeCenterScreenState extends State<NoticeCenterScreen>
    with SingleTickerProviderStateMixin {
  static const _tabs = [
    NoticeTab.novelUpdate,
    NoticeTab.system,
    NoticeTab.reply,
  ];

  late final TabController _tabController;
  final Map<NoticeTab, _NoticeTabData> _data = {
    for (final tab in NoticeTab.values) tab: _NoticeTabData(),
  };
  String? _csrfToken;
  Future<String>? _csrfFuture;
  final Map<NoticeTab, EasyRefreshController> _refreshControllers = {};
  final NoticeUnreadStore _unreadStore = const NoticeUnreadStore();
  final NoticeCenterCacheStore _noticeCache = const NoticeCenterCacheStore();
  final Map<NoticeTab, NoticeUnreadState> _unreadStates = {};
  final Set<NoticeTab> _openingTabs = <NoticeTab>{};
  bool _onlyUnread = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      animationDuration: tabAnimationDuration(context),
      length: _tabs.length,
      vsync: this,
      initialIndex: _tabs.indexOf(widget.initialTab),
    )..addListener(_onTabChanged);
    unawaited(_openTab(widget.initialTab));
  }

  EasyRefreshController _controllerFor(NoticeTab tab) =>
      _refreshControllers.putIfAbsent(tab, EasyRefreshController.new);

  @override
  void dispose() {
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    for (final controller in _refreshControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onTabChanged() {
    if (mounted) {
      setState(() {});
    }
    final tab = _tabs[_tabController.index];
    final data = _data[tab]!;
    if (!data.loaded &&
        !data.loading &&
        !_openingTabs.contains(tab)) {
      unawaited(_openTab(tab));
    } else if (_onlyUnread) {
      unawaited(_loadUnreadPages(tab));
    }
  }

  Future<String> _ensureCsrfToken() async {
    final existing = _csrfToken;
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final future =
        _csrfFuture ??= getIt<MasiroRepository>().getNoticeCsrfToken();
    try {
      final token = await future;
      _csrfToken = token;
      return token;
    } finally {
      _csrfFuture = null;
    }
  }

  Future<List<NoticeItem>> _applyLocalUnread(
    NoticeTab tab,
    List<NoticeItem> items,
    int serverUnread,
  ) async {
    if (tab == NoticeTab.novelUpdate || items.isEmpty) {
      return items;
    }
    final currentUser = await getIt<UserRepository>().getCurrentUser();
    if (currentUser == null) {
      return items;
    }
    var state = _unreadStates[tab] ??
        await _unreadStore.load(currentUser.userId, tab);
    final unread = Set<String>.of(state.unreadIds);
    final seen = Set<String>.of(state.seenIds);
    if (!state.seeded) {
      final count = serverUnread.clamp(0, items.length).toInt();
      for (var index = 0; index < count; index++) {
        unread.add(items[index].id);
      }
      for (final item in items) {
        seen.add(item.id);
      }
      state = state.copyWith(
        unreadIds: unread,
        seenIds: seen,
        lastServerUnread: serverUnread,
        seeded: true,
      );
    } else {
      var newUnread = serverUnread > state.lastServerUnread
          ? serverUnread - state.lastServerUnread
          : 0;
      for (final item in items) {
        if (seen.contains(item.id) || unread.contains(item.id)) {
          continue;
        }
        if (newUnread > 0) {
          unread.add(item.id);
          newUnread--;
        }
        seen.add(item.id);
      }
      state = state.copyWith(
        unreadIds: unread,
        seenIds: seen,
        lastServerUnread: serverUnread,
      );
    }
    await _unreadStore.save(currentUser.userId, tab, state);
    _unreadStates[tab] = state;
    return [
      for (final item in items)
        item.copyWith(isRead: !state.unreadIds.contains(item.id)),
    ];
  }

  Future<void> _markNoticeReadLocally(NoticeItem item) async {
    if (item.tab == NoticeTab.novelUpdate || item.isRead) {
      return;
    }
    final currentUser = await getIt<UserRepository>().getCurrentUser();
    if (currentUser == null) {
      return;
    }
    final state = _unreadStates[item.tab] ??
        await _unreadStore.load(currentUser.userId, item.tab);
    final unread = Set<String>.of(state.unreadIds)..remove(item.id);
    final seen = Set<String>.of(state.seenIds)..add(item.id);
    final next = state.copyWith(unreadIds: unread, seenIds: seen);
    await _unreadStore.save(currentUser.userId, item.tab, next);
    _unreadStates[item.tab] = next;
    if (!mounted) {
      return;
    }
    final data = _data[item.tab]!;
    final index = data.items.indexWhere((entry) => entry.id == item.id);
    if (index >= 0) {
      setState(() {
        data.items[index] = data.items[index].copyWith(isRead: true);
      });
      await _saveNoticeCache(item.tab);
    }
  }

  Future<void> _loadUnreadPages(NoticeTab tab) async {
    final data = _data[tab]!;
    var guard = 0;
    while (mounted && data.hasMore && guard < 5) {
      final unread = data.items.where((item) => !item.isRead).length;
      if (tab == NoticeTab.novelUpdate || unread >= data.serverUnread) {
        break;
      }
      await _loadMore(tab);
      guard++;
    }
  }

  Future<void> _openTab(NoticeTab tab) async {
    final data = _data[tab]!;
    if (data.loading ||
        data.loadingMore ||
        data.loaded ||
        _openingTabs.contains(tab)) {
      return;
    }
    _openingTabs.add(tab);
    try {
      await _loadCached(tab);
      if (!mounted) {
        return;
      }
      await _loadTab(tab, revalidate: data.loaded);
    } finally {
      _openingTabs.remove(tab);
    }
  }

  Future<void> _loadCached(NoticeTab tab) async {
    final currentUser = await getIt<UserRepository>().getCurrentUser();
    final userId = currentUser?.userId ?? 0;
    if (userId <= 0) {
      return;
    }
    final data = _data[tab]!;
    if (tab == NoticeTab.novelUpdate) {
      final cached = await NovelNoticeStore.instance.load(userId);
      if (cached.isEmpty) {
        return;
      }
      await NovelBlacklistStore.instance.ensureLoaded();
      final visible = cached
          .where(
            (item) => !NovelBlacklistStore.instance.contains(item.novelId),
          )
          .toList();
      if (!mounted) {
        return;
      }
      setState(() {
        data.items
          ..clear()
          ..addAll(visible);
        data.page = 1;
        data.hasMore = false;
        data.loaded = true;
        data.loading = false;
        data.error = null;
      });
      return;
    }
    final snapshot = await _noticeCache.load(userId, tab);
    if (snapshot == null) {
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      data.items
        ..clear()
        ..addAll(snapshot.items);
      data.page = snapshot.page;
      data.hasMore = snapshot.hasMore;
      data.serverUnread = snapshot.serverUnread;
      data.loaded = true;
      data.loading = false;
      data.error = null;
    });
  }

  Future<void> _saveNoticeCache(NoticeTab tab) async {
    if (tab == NoticeTab.novelUpdate) {
      return;
    }
    final currentUser = await getIt<UserRepository>().getCurrentUser();
    final userId = currentUser?.userId ?? 0;
    if (userId <= 0) {
      return;
    }
    final data = _data[tab]!;
    await _noticeCache.save(
      userId,
      tab,
      NoticeCenterCacheSnapshot(
        items: List<NoticeItem>.from(data.items),
        page: data.page,
        hasMore: data.hasMore,
        serverUnread: data.serverUnread,
      ),
    );
  }

  bool _sameNoticeItems(List<NoticeItem> a, List<NoticeItem> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      final x = a[i];
      final y = b[i];
      if (x.id != y.id ||
          x.tab != y.tab ||
          x.title != y.title ||
          x.content != y.content ||
          x.createdAt != y.createdAt ||
          x.avatar != y.avatar ||
          x.userName != y.userName ||
          x.userId != y.userId ||
          x.targetUrl != y.targetUrl ||
          x.contextText != y.contextText ||
          x.novelId != y.novelId ||
          x.novelTitle != y.novelTitle ||
          x.isRead != y.isRead) {
        return false;
      }
    }
    return true;
  }

  Future<void> _loadTab(
    NoticeTab tab, {
    bool reset = false,
    bool revalidate = false,
    bool silent = false,
  }) async {
    final data = _data[tab]!;
    if (data.loading || data.loadingMore) {
      return;
    }
    if (data.loaded && !reset && !revalidate) {
      return;
    }
    if (!data.loaded) {
      setState(() {
        data.loading = true;
        data.error = null;
      });
    } else {
      data.loading = true;
      data.error = null;
    }
    try {
      if (tab == NoticeTab.novelUpdate) {
        final currentUser = await getIt<UserRepository>().getCurrentUser();
        if (currentUser == null) {
          throw StateError('当前未登录');
        }
        final items = await getIt<MasiroRepository>().getNovelNotices(
          userId: currentUser.userId,
          backfillHistory: true,
        );
        await NovelBlacklistStore.instance.ensureLoaded();
        final visible = items
            .where(
              (item) => !NovelBlacklistStore.instance.contains(item.novelId),
            )
            .toList();
        if (!mounted) {
          return;
        }
        final wasLoaded = data.loaded;
        final changed = !_sameNoticeItems(data.items, visible);
        if (changed || !wasLoaded) {
          setState(() {
            data.items
              ..clear()
              ..addAll(visible);
            data.page = 1;
            data.hasMore = false;
            data.loaded = true;
            data.loading = false;
            data.error = null;
          });
        } else {
          data.page = 1;
          data.hasMore = false;
          data.loaded = true;
          data.loading = false;
          data.error = null;
        }
      } else {
        final token = await _ensureCsrfToken();
        final currentUser = await getIt<UserRepository>().getCurrentUser();
        if (currentUser == null) {
          throw StateError('当前未登录');
        }
        var serverUnread = 0;
        try {
          final counts =
              await getIt<MasiroRepository>().getUnreadNoticeBreakdown();
          serverUnread = tab == NoticeTab.system
              ? counts.system
              : counts.reply;
        } catch (_) {
          // 未读数失败不阻断消息列表；本地已读状态仍可用于筛选。
        }
        var page = tab == NoticeTab.system
            ? await getIt<MasiroRepository>().loadSystemNotices(
                page: 1,
                csrfToken: token,
              )
            : await getIt<MasiroRepository>().loadReplyNotices(
                page: 1,
                csrfToken: token,
              );
        final items = <NoticeItem>[...page.items];
        var dataPage = page.page;
        var dataHasMore = page.hasMore;
        var loadedPages = 1;
        // 服务端未读数大于第一页时继续补齐，最多 5 页，避免只筛出第一页的未读。
        while (dataHasMore &&
            items.length < serverUnread &&
            loadedPages < 5) {
          page = tab == NoticeTab.system
              ? await getIt<MasiroRepository>().loadSystemNotices(
                  page: dataPage + 1,
                  csrfToken: token,
                )
              : await getIt<MasiroRepository>().loadReplyNotices(
                  page: dataPage + 1,
                  csrfToken: token,
                );
          items.addAll(page.items);
          dataPage = page.page;
          dataHasMore = page.hasMore;
          loadedPages++;
        }
        final applied = await _applyLocalUnread(tab, items, serverUnread);
        if (!mounted) {
          return;
        }
        final wasLoaded = data.loaded;
        final changed = !_sameNoticeItems(data.items, applied) ||
            data.page != dataPage ||
            data.hasMore != dataHasMore ||
            data.serverUnread != serverUnread;
        if (changed || !wasLoaded) {
          setState(() {
            data.items
              ..clear()
              ..addAll(applied);
            data.page = dataPage;
            data.hasMore = dataHasMore;
            data.serverUnread = serverUnread;
            data.loaded = true;
            data.loading = false;
            data.error = null;
          });
          await _saveNoticeCache(tab);
        } else {
          data.page = dataPage;
          data.hasMore = dataHasMore;
          data.serverUnread = serverUnread;
          data.loaded = true;
          data.loading = false;
          data.error = null;
        }
        if (_onlyUnread) {
          unawaited(_loadUnreadPages(tab));
        }
      }
    } catch (error, stackTrace) {
      getIt<Logger>().e(
        'notice center load failed tab=$tab',
        error: error,
        stackTrace: stackTrace,
      );
      if (!mounted) {
        return;
      }
      final message = toFailure(error).localizedMessage(context.localizations());
      data.loading = false;
      data.error = message;
      if (data.items.isEmpty || !silent) {
        setState(() {});
      }
      if (data.items.isNotEmpty && !silent) {
        message.toast();
      }
    }
  }

  Future<void> _loadMore(NoticeTab tab) async {
    final data = _data[tab]!;
    if (tab == NoticeTab.novelUpdate ||
        !data.loaded ||
        !data.hasMore ||
        data.loading ||
        data.loadingMore) {
      return;
    }
    setState(() => data.loadingMore = true);
    try {
      final token = await _ensureCsrfToken();
      final page = tab == NoticeTab.system
          ? await getIt<MasiroRepository>().loadSystemNotices(
              page: data.page + 1,
              csrfToken: token,
            )
          : await getIt<MasiroRepository>().loadReplyNotices(
              page: data.page + 1,
              csrfToken: token,
            );
      final applied =
          await _applyLocalUnread(tab, page.items, data.serverUnread);
      if (!mounted) {
        return;
      }
      setState(() {
        data.items.addAll(applied);
        data.page = page.page;
        data.hasMore = page.hasMore;
        data.loadingMore = false;
      });
      await _saveNoticeCache(tab);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => data.loadingMore = false);
      toFailure(error)
          .localizedMessage(context.localizations())
          .toast();
    }
  }

  Future<void> _openNotice(NoticeItem item) async {
    if (item.tab == NoticeTab.novelUpdate && !item.isRead) {
      final currentUser = await getIt<UserRepository>().getCurrentUser();
      if (currentUser != null) {
        await getIt<MasiroRepository>().markNovelNoticeRead(
          userId: currentUser.userId,
          id: item.id,
        );
        if (mounted) {
          final data = _data[NoticeTab.novelUpdate]!;
          final index = data.items.indexWhere((entry) => entry.id == item.id);
          if (index >= 0) {
            setState(() {
              data.items[index] = data.items[index].copyWith(isRead: true);
            });
          }
        }
      }
    }
    if (item.tab != NoticeTab.novelUpdate && !item.isRead) {
      await _markNoticeReadLocally(item);
    }
    if (item.tab == NoticeTab.reply &&
        await _openReplyNotice(item)) {
      return;
    }
    final target = item.targetUrl.trim();
    if (target.isEmpty) {
      return;
    }
    final url = target.startsWith('http')
        ? target
        : 'https://masiro.me/${target.replaceFirst(RegExp(r'^/+'), '')}';
    final uri = Uri.tryParse(url);
    if (uri == null) {
      return;
    }
    if (uri.host.endsWith('masiro.me')) {
      switch (uri.path) {
        case '/admin/novelReading':
          final chapterId = int.tryParse(uri.queryParameters['cid'] ?? '');
          if (chapterId != null && chapterId > 0) {
            await _openChapter(uri, chapterId);
            return;
          }
        case '/admin/novelView':
          final novelId = int.tryParse(uri.queryParameters['novel_id'] ?? '');
          if (novelId != null && novelId > 0) {
            if (!mounted) {
              return;
            }
            await context.push(RoutePath.novel, extra: {'novelId': novelId});
            return;
          }
        case '/admin/userCenterShow':
          final userId = int.tryParse(uri.queryParameters['user_id'] ?? '');
          if (userId != null && userId > 0) {
            _openUser(userId);
            return;
          }
      }
    }
    if (!mounted) {
      return;
    }
    if (masiroLinkTargetFromUrl(url) != null) {
      await openMasiroContentLink(context, url);
      return;
    }
    await context.push(
      RoutePath.webView,
      extra: {
        'url': uri.toString(),
        'title': item.title.isNotEmpty
            ? item.title
            : _localized(context, zh: '消息', en: 'Message'),
      },
    );
  }

  Future<bool> _openReplyNotice(NoticeItem item) async {
    final info = await _replyMiddleInfo(item);
    if (info == null || info.url.isEmpty) {
      return false;
    }
    final uri = _absoluteUri(info.url);
    if (uri == null || !uri.host.endsWith('masiro.me')) {
      return false;
    }
    if (uri.path == '/admin/novelView') {
      final novelId = int.tryParse(uri.queryParameters['novel_id'] ?? '');
      if (novelId != null && novelId > 0) {
        if (!mounted) {
          return true;
        }
        await context.push(
          RoutePath.comments,
          extra: {
            'novelId': novelId,
            'targetCommentId': info.commentId,
            'topCommentId': info.topCommentId,
          },
        );
        return true;
      }
    }
    if (uri.path == '/admin/novelReading') {
      final chapterId = int.tryParse(uri.queryParameters['cid'] ?? '');
      if (chapterId != null && chapterId > 0) {
        if (!mounted) {
          return true;
        }
        await context.push(
          RoutePath.comments,
          extra: {
            'chapterId': chapterId,
            'targetCommentId': info.commentId,
            'topCommentId': info.topCommentId,
          },
        );
        return true;
      }
    }
    return false;
  }

  Future<NoticeMiddleInfo?> _replyMiddleInfo(NoticeItem item) async {
    final targetUri = _absoluteUri(item.targetUrl);
    if (targetUri != null && targetUri.host.endsWith('masiro.me')) {
      if (targetUri.path == '/admin/novelView') {
        final novelId = int.tryParse(targetUri.queryParameters['novel_id'] ?? '');
        if (novelId != null && novelId > 0) {
          return NoticeMiddleInfo(
            url: targetUri.toString(),
            type: 1,
            novelId: novelId,
            chapterId: 0,
            postId: 0,
          );
        }
      }
      if (targetUri.path == '/admin/novelReading') {
        final chapterId = int.tryParse(targetUri.queryParameters['cid'] ?? '');
        if (chapterId != null && chapterId > 0) {
          return NoticeMiddleInfo(
            url: targetUri.toString(),
            type: 2,
            novelId: 0,
            chapterId: chapterId,
            postId: 0,
          );
        }
      }
      if (targetUri.path == '/admin/post') {
        final postId = int.tryParse(targetUri.queryParameters['post_id'] ?? '');
        if (postId != null && postId > 0) {
          return NoticeMiddleInfo(
            url: targetUri.toString(),
            type: 3,
            novelId: 0,
            chapterId: 0,
            postId: postId,
          );
        }
      }
      if (targetUri.path == '/admin/noticeMiddlePage') {
        final id = item.id.isNotEmpty
            ? item.id
            : targetUri.queryParameters['notice_id'] ?? '';
        return _fetchNoticeMiddleInfo(id);
      }
    }
    if (item.id.isNotEmpty) {
      return _fetchNoticeMiddleInfo(item.id);
    }
    return null;
  }

  Future<NoticeMiddleInfo?> _fetchNoticeMiddleInfo(String id) async {
    final noticeId = int.tryParse(id);
    if (noticeId == null || noticeId <= 0) {
      return null;
    }
    try {
      return await getIt<MasiroRepository>().getNoticeMiddleInfo(noticeId);
    } catch (_) {
      return null;
    }
  }

  Uri? _absoluteUri(String target) {
    final trimmed = target.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final url = trimmed.startsWith('http')
        ? trimmed
        : 'https://masiro.me/${trimmed.replaceFirst(RegExp(r'^/+'), '')}';
    return Uri.tryParse(url);
  }

  Future<void> _openChapter(Uri uri, int chapterId) async {
    int? novelId = int.tryParse(uri.queryParameters['novel_id'] ?? '');
    if (novelId == null || novelId <= 0) {
      try {
        novelId =
            await getIt<MasiroRepository>().resolveNovelIdForChapter(chapterId);
      } catch (_) {
        novelId = null;
      }
    }
    if (!mounted) {
      return;
    }
    if (novelId == null || novelId <= 0) {
      await context.push(
        RoutePath.webView,
        extra: {
          'url': uri.toString(),
          'title': _localized(context, zh: '消息', en: 'Message'),
        },
      );
      return;
    }
    await context.push(
      RoutePath.reader,
      extra: {'novelId': novelId, 'chapterId': chapterId},
    );
  }

  void _openUser(int userId) {
    if (userId <= 0) {
      return;
    }
    context.push('${RoutePath.userCenter}?user_id=$userId');
  }

  String _tabLabel(NoticeTab tab) {
    return switch (tab) {
      NoticeTab.novelUpdate =>
        _localized(context, zh: '小说更新', en: 'Novel updates'),
      NoticeTab.system =>
        _localized(context, zh: '系统消息', en: 'System notices'),
      NoticeTab.reply => _localized(context, zh: '回复', en: 'Replies'),
    };
  }

  String _timeText(DateTime? time) {
    if (time == null) {
      return '';
    }
    final now = DateTime.now();
    final diff = now.difference(time);
    if (!diff.isNegative && diff.inDays < 30) {
      return timeAgo(time.toIso8601String());
    }
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }

  Future<void> _refreshTab(NoticeTab tab) => _loadTab(tab, reset: true);

  Widget _buildTab(NoticeTab tab) {
    final data = _data[tab]!;
    if (data.loading && !data.loaded && data.items.isEmpty) {
      return EasyRefresh(
        controller: _controllerFor(tab),
        header: classicHeader(context),
        onRefresh: () => _refreshTab(tab),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(
              height: 280,
              child: Center(child: AppLoadingIndicator()),
            ),
          ],
        ),
      );
    }
    if (data.error != null && !data.loaded && data.items.isEmpty) {
      final error = data.error!;
      return EasyRefresh(
        controller: _controllerFor(tab),
        header: classicHeader(context),
        onRefresh: () => _refreshTab(tab),
        child: LayoutBuilder(
          builder: (context, constraints) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              SizedBox(
                height: constraints.maxHeight,
                child: _buildError(
                  error,
                  () => _loadTab(tab, reset: true),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final visible = _onlyUnread
        ? data.items.where((item) => !item.isRead).toList(growable: false)
        : data.items;
    final emptyText = _onlyUnread
        ? _localized(context, zh: '没有未读消息', en: 'No unread messages')
        : _localized(context, zh: '暂无消息', en: 'No messages');
    return EasyRefresh(
      controller: _controllerFor(tab),
      header: classicHeader(context),
      onRefresh: () => _refreshTab(tab),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.pixels >=
              notification.metrics.maxScrollExtent - 240) {
            unawaited(_loadMore(tab));
          }
          return false;
        },
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: visible.isEmpty
              ? 1
              : visible.length + (data.loaded ? 1 : 0),
          itemBuilder: (context, index) {
            if (visible.isEmpty) {
              if (data.loadingMore) {
                return const SizedBox(
                  height: 280,
                  child: Center(child: AppLoadingIndicator()),
                );
              }
              return SizedBox(
                height: 280,
                child: Center(
                  child: Text(emptyText),
                ),
              );
            }
            if (index >= visible.length) {
              if (data.loadingMore) {
                return const Padding(
                  padding: EdgeInsets.all(18),
                  child: Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: AppLoadingIndicator(strokeWidth: 2.5),
                    ),
                  ),
                );
              }
              if (!data.hasMore) {
                return Padding(
                  padding: const EdgeInsets.all(18),
                  child: Center(
                    child: Text(
                      _localized(
                        context,
                        zh: '没有更多了',
                        en: 'No more messages',
                      ),
                    ),
                  ),
                );
              }
              return const SizedBox(height: 48);
            }
            return _buildNoticeCard(visible[index]);
          },
        ),
      ),
    );
  }

  Widget _buildNoticeCard(NoticeItem item) {
    final scheme = Theme.of(context).colorScheme;
    final isReply = item.tab == NoticeTab.reply;
    final time = _timeText(item.createdAt);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      elevation: 0,
      color: scheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: item.targetUrl.isEmpty ? null : () => _openNotice(item),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: isReply
              ? _buildReplyBody(item, time, scheme)
              : _buildNoticeBody(item, time, scheme),
        ),
      ),
    );
  }

  Widget _buildNoticeBody(
    NoticeItem item,
    String time,
    ColorScheme scheme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (item.tab == NoticeTab.novelUpdate && !item.isRead) ...[
              Padding(
                padding: const EdgeInsets.only(top: 7, right: 7),
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: scheme.error,
                  ),
                ),
              ),
            ],
            Expanded(
              child: Text(
                item.title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
            if (time.isNotEmpty) ...[
              const SizedBox(width: 8),
              Text(time, style: Theme.of(context).textTheme.labelSmall),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Text(item.content, style: Theme.of(context).textTheme.bodyMedium),
        if (item.contextText.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            item.contextText,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ],
    );
  }

  Widget _buildReplyBody(
    NoticeItem item,
    String time,
    ColorScheme scheme,
  ) {
    final avatar = (item.avatar.isEmpty
            ? MasiroUrl.defaultAvatar
            : item.avatar)
        .toUrl();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          customBorder: const CircleBorder(),
          onTap: item.userId > 0 ? () => _openUser(item.userId) : null,
          child: ClipOval(
            child: CachedImage(
              width: 44,
              height: 44,
              url: avatar,
                  cacheKind: ImageCacheKind.avatar,
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: item.userId > 0
                          ? () => _openUser(item.userId)
                          : null,
                      child: Text(
                        item.userName.isEmpty ? '-' : item.userName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                  ),
                  if (time.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Text(time, style: Theme.of(context).textTheme.labelSmall),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Text(item.content, style: Theme.of(context).textTheme.bodyMedium),
              if (item.contextText.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  item.contextText,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  int get _novelUnreadCount => _data[NoticeTab.novelUpdate]!.items
      .where((item) => !item.isRead)
      .length;

  bool get _hasUnreadNovelUpdates => _novelUnreadCount > 0;

  Future<void> _markAllNovelRead() async {
    final currentUser = await getIt<UserRepository>().getCurrentUser();
    if (currentUser == null) {
      return;
    }
    await getIt<MasiroRepository>().markAllNovelNoticesRead(
      userId: currentUser.userId,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      final data = _data[NoticeTab.novelUpdate]!;
      for (var index = 0; index < data.items.length; index++) {
        data.items[index] = data.items[index].copyWith(isRead: true);
      }
    });
    _localized(context, zh: '已全部标为已读', en: 'Marked all as read').toast();
  }

  Widget _buildError(String message, VoidCallback onRetry) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onRetry,
              child: Text(_localized(context, zh: '重试', en: 'Retry')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(_localized(context, zh: '消息', en: 'Messages')),
        actions: [
          if (_tabController.index == 0 && _hasUnreadNovelUpdates)
            IconButton(
              tooltip: _localized(context, zh: '全部已读', en: 'Mark all read'),
              onPressed: _markAllNovelRead,
              icon: const Icon(Icons.done_all_rounded),
            ),
          IconButton(
            tooltip: _onlyUnread
                ? _localized(context, zh: '显示全部', en: 'Show all')
                : _localized(context, zh: '只看未读', en: 'Unread only'),
            onPressed: () {
              setState(() => _onlyUnread = !_onlyUnread);
              if (_onlyUnread) {
                unawaited(_loadUnreadPages(_tabs[_tabController.index]));
              }
            },
            icon: Icon(
              _onlyUnread
                  ? Icons.filter_alt_rounded
                  : Icons.filter_alt_outlined,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          TabBar(
            controller: _tabController,
            tabs: [
              for (final tab in _tabs)
                Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_tabLabel(tab)),
                      if (tab == NoticeTab.novelUpdate &&
                          _novelUnreadCount > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [for (final tab in _tabs) _buildTab(tab)],
            ),
          ),
        ],
      ),
    );
  }
}

class _NoticeTabData {
  final List<NoticeItem> items = [];
  bool loaded = false;
  bool loading = false;
  bool loadingMore = false;
  bool hasMore = false;
  String? error;
  int page = 0;
  int serverUnread = 0;
}

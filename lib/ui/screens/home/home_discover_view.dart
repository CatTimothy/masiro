import 'dart:async';
import 'dart:math' as math;

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/screen/home/home_screen_bloc.dart';
import 'package:masiro/data/network/home_sections_parser.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/profile_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/data/sync/sync_events.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/home_quick_menu.dart';
import 'package:masiro/misc/home_tab_notifier.dart';
import 'package:masiro/misc/masiro_content_link.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/sign_in_notifier.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:masiro/ui/widgets/keyboard_control.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

String _resolveBannerUrl(String raw) {
  final value = raw.trim();
  if (value.isEmpty) {
    return '';
  }
  if (value.startsWith('http://') || value.startsWith('https://')) {
    return value;
  }
  if (value.startsWith('//')) {
    return 'https:$value';
  }
  return Uri.parse('${MasiroUrl.baseUrlWithoutSlash}/admin/')
      .resolve(value)
      .toString();
}

/// 首页最左侧的「发现」页：站点轮播图 + 本地快捷菜单。
class HomeDiscoverView extends StatefulWidget {
  const HomeDiscoverView({
    required this.banners,
    this.controller,
    this.headerRefreshController,
    super.key,
  });

  final List<HomeBanner> banners;
  final ScrollController? controller;
  final EasyRefreshController? headerRefreshController;

  @override
  State<HomeDiscoverView> createState() => _HomeDiscoverViewState();
}

class _HomeDiscoverViewState extends State<HomeDiscoverView> {
  final _prefs = PreferencesRepository();
  List<String> _selectedIds = const [];
  StreamSubscription? _syncSubscription;
  StreamSubscription? _appliedSubscription;
  bool _landscapeMode = false;

  @override
  void initState() {
    super.initState();
    homeDiscoverRefreshTrigger.addListener(_onHomeDiscoverRefresh);
    _selectedIds = _prefs.homeQuickMenuIds;
    _syncSubscription = SyncEvents.instance.changes.listen((_) {
      _reloadMenu();
    });
    _appliedSubscription = SyncEvents.instance.applied.listen((_) {
      _reloadMenu();
    });
  }

  @override
  void dispose() {
    _syncSubscription?.cancel();
    _appliedSubscription?.cancel();
    homeDiscoverRefreshTrigger.removeListener(_onHomeDiscoverRefresh);
    super.dispose();
  }

  void _onHomeDiscoverRefresh() {
    if (!mounted || _landscapeMode) {
      return;
    }
    final controller = widget.headerRefreshController;
    if (controller != null) {
      unawaited(controller.callRefresh());
    }
  }

  void _reloadMenu() {
    if (!mounted) {
      return;
    }
    final next = _prefs.homeQuickMenuIds;
    if (next.join('\u0000') == _selectedIds.join('\u0000')) {
      return;
    }
    setState(() => _selectedIds = next);
  }

  Future<void> _openCustomize() async {
    final result = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (context) => _QuickMenuPicker(
        initialIds: _selectedIds.toSet(),
      ),
    );
    if (result == null) {
      return;
    }
    await _prefs.setHomeQuickMenuIds(result);
    if (mounted) {
      setState(() => _selectedIds = result);
    }
  }

  Future<void> _runQuickAction(
    BuildContext context,
    HomeQuickMenuAction action,
  ) async {
    switch (action.type) {
      case HomeQuickMenuActionType.manualSignIn:
        await _manualSignIn(context);
      case HomeQuickMenuActionType.discover:
        final controller = widget.controller;
        if (controller != null && controller.hasClients) {
          await controller.animateOrJumpTo(
            context,
            0,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        }
      case HomeQuickMenuActionType.search:
        await context.push(
          action.route ?? RoutePath.search,
          extra: {
            'keyword': '',
            'filter': action.filter ?? NovelFilter.none,
          },
        );
      case HomeQuickMenuActionType.navigate:
        final route = action.route;
        if (route != null) {
          await context.push(route);
        }
    }
  }

  Future<void> _manualSignIn(BuildContext context) async {
    final localizations = context.localizations();
    try {
      final count = await getIt<UserRepository>().signInAllAccounts();
      notifySignInFinished();
      getIt<ProfileRepository>().setNeedsRefresh(true);
      if (!context.mounted) {
        return;
      }
      if (count > 0) {
        localizations.autoSignInDone(count).toast();
      } else {
        localizations.signInNothingToDo.toast();
      }
    } catch (_) {
      if (context.mounted) {
        localizations.errorUnknown.toast();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = <HomeQuickMenuAction>[
      for (final action in homeQuickMenuActions)
        if (_selectedIds.contains(action.id)) action,
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final isLandscape = constraints.maxWidth > constraints.maxHeight &&
            constraints.maxWidth >= 600 &&
            widget.banners.isNotEmpty;
        if (!isLandscape) {
          _landscapeMode = false;
          return _buildPortrait(context, selected);
        }
        const horizontal = 16.0;
        const top = 8.0;
        const bottom = 16.0;
        const gap = 16.0;
        const menuMinWidth = 220.0;
        final height = constraints.maxHeight - top - bottom;
        final width = constraints.maxWidth - horizontal * 2;
        if (height <= 80 || width <= 420) {
          _landscapeMode = false;
          return _buildPortrait(context, selected);
        }
        final maxLeft = math.min(
          width - gap - menuMinWidth,
          width * 0.58,
        );
        if (maxLeft <= 80) {
          _landscapeMode = false;
          return _buildPortrait(context, selected);
        }
        final leftWidth = math.min(height * _bannerAspectRatio, maxLeft);
        _landscapeMode = true;
        return _DiscoverLandscapeRefresh(
          key: const ValueKey('discover-landscape'),
          banners: widget.banners,
          controller: widget.controller,
          menuHeader: _menuHeader(context),
          menuEntries: _menuEntries(context, selected),
          height: height,
          leftWidth: leftWidth,
          gap: gap,
          padding: const EdgeInsets.fromLTRB(horizontal, top, horizontal, bottom),
        );
      },
    );
  }

  double get _bannerAspectRatio {
    if (widget.banners.isEmpty) {
      return 1.2;
    }
    final ratio = widget.banners.first.aspectRatio;
    if (ratio.isFinite && ratio > 0.3 && ratio < 8) {
      return ratio;
    }
    // 旧缓存/静态兜底没有容器比例时，使用接近站点竖屏轮播的默认比例。
    return 1.2;
  }

  Widget _menuHeader(BuildContext context) {
    final localizations = context.localizations();
    return Row(
      children: [
        Expanded(
          child: Text(
            localizations.quickMenu,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        TextButton.icon(
          onPressed: _openCustomize,
          icon: const Icon(Icons.edit_outlined, size: 18),
          label: Text(localizations.customize),
        ),
      ],
    );
  }

  Widget _menuEntries(
    BuildContext context,
    List<HomeQuickMenuAction> selected,
  ) {
    final localizations = context.localizations();
    if (selected.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Text(
          localizations.quickMenuEmpty,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final action in selected)
          _QuickMenuChip(
            label: action.label,
            onTap: () => _runQuickAction(context, action),
          ),
      ],
    );
  }

  Widget _buildPortrait(
    BuildContext context,
    List<HomeQuickMenuAction> selected,
  ) {
    return EasyRefresh(
      controller: widget.headerRefreshController,
      header: classicHeader(context),
      onRefresh: () => context.read<HomeScreenBloc>().refresh(),
      child: ListView(
        controller: widget.controller,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (widget.banners.isNotEmpty)
            AspectRatio(
              aspectRatio: _bannerAspectRatio,
              child: _BannerCarousel(banners: widget.banners),
            ),
          if (widget.banners.isNotEmpty) const SizedBox(height: 16),
          _menuHeader(context),
          const SizedBox(height: 4),
          _menuEntries(context, selected),
        ],
      ),
    );
  }
}

/// 横屏发现页：自绘整页刷新只存在于这个子组件里，横竖屏切换时整体销毁，
/// 避免横屏下拉状态、动画控制器和竖屏 EasyRefresh 状态互相污染。
class _DiscoverLandscapeRefresh extends StatefulWidget {
  const _DiscoverLandscapeRefresh({
    required this.banners,
    required this.controller,
    required this.menuHeader,
    required this.menuEntries,
    required this.height,
    required this.leftWidth,
    required this.gap,
    required this.padding,
    super.key,
  });

  final List<HomeBanner> banners;
  final ScrollController? controller;
  final Widget menuHeader;
  final Widget menuEntries;
  final double height;
  final double leftWidth;
  final double gap;
  final EdgeInsets padding;

  @override
  State<_DiscoverLandscapeRefresh> createState() =>
      _DiscoverLandscapeRefreshState();
}

class _DiscoverLandscapeRefreshState
    extends State<_DiscoverLandscapeRefresh>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pullController;
  double _pullFrom = 0;
  double _pullTo = 0;
  double _pullOffset = 0;
  bool _listDraggingPull = false;
  bool _headerDraggingPull = false;
  bool _refreshing = false;
  bool _showRefreshResult = false;
  bool _refreshFailed = false;
  DateTime _lastRefreshAt = DateTime.now();
  static const double _pullThreshold = 70;
  static const double _pullRefreshOffset = 70;
  static const double _maxPullOffset = 112;

  @override
  void initState() {
    super.initState();
    homeDiscoverRefreshTrigger.addListener(_onHomeDiscoverRefresh);
    _pullController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    )..addListener(() {
        if (!mounted) {
          return;
        }
        setState(() {
          _pullOffset = _pullFrom + (_pullTo - _pullFrom) * _pullController.value;
        });
      });
  }

  @override
  void dispose() {
    homeDiscoverRefreshTrigger.removeListener(_onHomeDiscoverRefresh);
    _pullController.dispose();
    super.dispose();
  }

  void _onHomeDiscoverRefresh() {
    if (!mounted) {
      return;
    }
    unawaited(_startPageRefresh());
  }

  bool get _draggingPull => _listDraggingPull || _headerDraggingPull;

  bool get _rightListAtTop {
    final controller = widget.controller;
    return controller == null ||
        !controller.hasClients ||
        controller.offset <= 0.5;
  }

  void _onHeaderDragStart(DragStartDetails details) {
    if (_refreshing || _showRefreshResult || !_rightListAtTop) {
      return;
    }
    _pullController.stop();
    _headerDraggingPull = true;
  }

  void _onHeaderDragUpdate(DragUpdateDetails details) {
    if (!_headerDraggingPull || _refreshing || _showRefreshResult) {
      return;
    }
    setState(() {
      _pullOffset = math.min(
        _maxPullOffset,
        math.max(0.0, _pullOffset + details.delta.dy),
      );
    });
  }

  void _onHeaderDragEnd(DragEndDetails details) {
    if (!_headerDraggingPull) {
      return;
    }
    _headerDraggingPull = false;
    _finishPull();
  }

  void _onHeaderDragCancel() {
    if (!_headerDraggingPull) {
      return;
    }
    _headerDraggingPull = false;
    _finishPull();
  }

  bool _onListScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (notification is OverscrollNotification) {
      final delta = notification.dragDetails?.delta.dy;
      if (delta == null ||
          delta <= 0 ||
          _refreshing ||
          _showRefreshResult ||
          notification.metrics.pixels >
              notification.metrics.minScrollExtent + 0.5) {
        return false;
      }
      _pullController.stop();
      _listDraggingPull = true;
      setState(() {
        _pullOffset = math.min(
          _maxPullOffset,
          math.max(0.0, _pullOffset + delta),
        );
      });
    } else if (notification is ScrollEndNotification && _listDraggingPull) {
      _finishPull();
    }
    return false;
  }

  void _finishPull() {
    if (!_draggingPull) {
      return;
    }
    _listDraggingPull = false;
    _headerDraggingPull = false;
    if (!_refreshing &&
        !_showRefreshResult &&
        _pullOffset >= _pullThreshold) {
      unawaited(_startPageRefresh());
    } else {
      _animatePull(0);
    }
  }

  void _animatePull(double target) {
    _pullController.stop();
    if (reduceMotionOf(context)) {
      setState(() => _pullOffset = target);
      return;
    }
    _pullFrom = _pullOffset;
    _pullTo = target;
    _pullController.forward(from: 0);
  }

  Future<void> _startPageRefresh() async {
    if (_refreshing || _showRefreshResult) {
      return;
    }
    setState(() {
      _refreshing = true;
      _refreshFailed = false;
      _showRefreshResult = false;
    });
    _animatePull(_pullRefreshOffset);
    var failed = false;
    try {
      await context.read<HomeScreenBloc>().refresh();
    } catch (_) {
      failed = true;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _refreshing = false;
      _refreshFailed = failed;
      _showRefreshResult = true;
      _lastRefreshAt = DateTime.now();
    });
    await Future<void>.delayed(const Duration(milliseconds: 280));
    if (!mounted) {
      return;
    }
    setState(() => _showRefreshResult = false);
    _animatePull(0);
  }

  Widget _buildRefreshHeader(BuildContext context) {
    final localizations = context.localizations();
    final textStyle = Theme.of(context).textTheme.titleMedium;
    final messageStyle = Theme.of(context).textTheme.bodySmall;
    final armed = _pullOffset >= _pullThreshold;
    String title;
    Widget icon;
    if (_refreshing) {
      title = localizations.easyRefreshProcessingText;
      icon = const SizedBox(
        width: 20,
        height: 20,
        child: AppLoadingIndicator(strokeWidth: 2.4),
      );
    } else if (_showRefreshResult) {
      title = _refreshFailed
          ? localizations.easyRefreshFailedText
          : localizations.easyRefreshProcessedText;
      icon = Icon(
        _refreshFailed ? Icons.error_outline : Icons.done,
        size: 24,
      );
    } else {
      title = armed
          ? localizations.easyRefreshArmedText
          : localizations.easyRefreshDragText;
      icon = AnimatedRotation(
        turns: armed ? 0.5 : 0,
        duration: motionDuration(context, const Duration(milliseconds: 200)),
        curve: Curves.easeOut,
        child: const Icon(Icons.arrow_downward_rounded, size: 24),
      );
    }
    final minute = _lastRefreshAt.minute.toString().padLeft(2, '0');
    final message = localizations.easyRefreshMessageText.replaceAll(
      '%T',
      '${_lastRefreshAt.hour}:$minute',
    );
    return SizedBox(
      height: _pullThreshold,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(width: 24, child: Center(child: icon)),
          const SizedBox(width: 16),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: textStyle),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(message, style: messageStyle),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMenu(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: _onHeaderDragStart,
          onVerticalDragUpdate: _onHeaderDragUpdate,
          onVerticalDragEnd: _onHeaderDragEnd,
          onVerticalDragCancel: _onHeaderDragCancel,
          child: widget.menuHeader,
        ),
        const SizedBox(height: 4),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: _onListScrollNotification,
            child: ListView(
              controller: widget.controller,
              physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics(),
              ),
              padding: EdgeInsets.zero,
              children: [widget.menuEntries],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: widget.padding,
      child: ClipRect(
        child: Stack(
          children: [
            if (_pullOffset > 0 || _refreshing || _showRefreshResult)
              Positioned(
                left: 0,
                right: 0,
                // 内容顶部只以左侧轮播图顶部为基准；刷新头在内容上方。
                top: _pullOffset - _pullThreshold,
                height: _pullThreshold,
                child: _buildRefreshHeader(context),
              ),
            Transform.translate(
              offset: Offset(0, _pullOffset),
              child: SizedBox(
                height: widget.height,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: widget.leftWidth,
                      child: _BannerCarousel(banners: widget.banners),
                    ),
                    SizedBox(width: widget.gap),
                    Expanded(child: _buildMenu(context)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickMenuChip extends StatelessWidget {
  const _QuickMenuChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ),
    );
  }
}

class _BannerCarousel extends StatefulWidget {
  const _BannerCarousel({required this.banners});

  final List<HomeBanner> banners;

  @override
  State<_BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<_BannerCarousel> {
  late final PageController _pageController;
  Timer? _timer;
  int _current = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _startAutoPlay();
  }

  @override
  void didUpdateWidget(covariant _BannerCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.banners.length != widget.banners.length) {
      _current = 0;
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
      _startAutoPlay();
    }
  }

  void _startAutoPlay() {
    _timer?.cancel();
    if (widget.banners.length < 2) {
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_pageController.hasClients) {
        return;
      }
      final next = (_current + 1) % widget.banners.length;
      _showBanner(next);
    });
  }

  void _showBanner(int index) {
    if (reduceMotionOf(context)) {
      _pageController.jumpToPage(index);
      return;
    }
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  VoidCallback? _openerFor(HomeBanner banner) {
    final url = _resolveBannerUrl(banner.url);
    return url.isEmpty
        ? null
        : () => unawaited(openMasiroContentLink(context, url));
  }

  /// 方向键切换上一张/下一张；到头后返回 false，让焦点离开轮播图。
  bool _turnBanner(bool forward) {
    final target = _current + (forward ? 1 : -1);
    if (target < 0 || target >= widget.banners.length) {
      return false;
    }
    _showBanner(target);
    _startAutoPlay();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardControl(
      onActivate: _current < widget.banners.length
          ? _openerFor(widget.banners[_current])
          : null,
      onAdjust: _turnBanner,
      child: _buildCarousel(context),
    );
  }

  Widget _buildCarousel(BuildContext context) {
    return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              controller: _pageController,
              itemCount: widget.banners.length,
              onPageChanged: (index) => setState(() => _current = index),
              itemBuilder: (context, index) {
                final banner = widget.banners[index];
                return GestureDetector(
                  onTap: _openerFor(banner),
                  child: CachedImage(
                    url: banner.imageUrl,
                    width: double.infinity,
                    height: double.infinity,
                    fit: BoxFit.cover,
                  ),
                );
              },
            ),
            if (widget.banners.length > 1)
              Positioned(
                left: 0,
                right: 0,
                bottom: 10,
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < widget.banners.length; i++)
                            Container(
                              width: i == _current ? 12 : 6,
                              height: 6,
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(
                                  alpha: i == _current ? 1 : 0.55,
                                ),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
    );
  }
}

class _QuickMenuPicker extends StatefulWidget {
  const _QuickMenuPicker({required this.initialIds});

  final Set<String> initialIds;

  @override
  State<_QuickMenuPicker> createState() => _QuickMenuPickerState();
}

class _QuickMenuPickerState extends State<_QuickMenuPicker> {
  late Set<String> _selected;

  @override
  void initState() {
    super.initState();
    _selected = Set<String>.of(widget.initialIds);
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return SafeArea(
      top: false,
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.82,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    localizations.quickMenuCustomize,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    localizations.quickMenuPickerHint,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                itemCount: homeQuickMenuActions.length,
                itemBuilder: (context, index) {
                  final action = homeQuickMenuActions[index];
                  return CheckboxListTile(
                    value: _selected.contains(action.id),
                    title: Text(action.label),
                    onChanged: (value) {
                      setState(() {
                        if (value ?? false) {
                          _selected.add(action.id);
                        } else {
                          _selected.remove(action.id);
                        }
                      });
                    },
                  );
                },
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => setState(
                      () => _selected = Set<String>.of(defaultHomeQuickMenuIds),
                    ),
                    child: Text(localizations.restoreDefault),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(localizations.cancel),
                  ),
                  const SizedBox(width: 4),
                  FilledButton(
                    onPressed: () {
                      final ordered = <String>[
                        for (final action in homeQuickMenuActions)
                          if (_selected.contains(action.id)) action.id,
                      ];
                      Navigator.of(context).pop(ordered);
                    },
                    child: Text(localizations.save),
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

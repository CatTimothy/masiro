import 'dart:async';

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
import 'package:masiro/misc/masiro_content_link.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/sign_in_notifier.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/ui/widgets/cached_image.dart';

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

  @override
  void initState() {
    super.initState();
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
    super.dispose();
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
          await controller.animateTo(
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
    final localizations = context.localizations();
    final selected = <HomeQuickMenuAction>[
      for (final action in homeQuickMenuActions)
        if (_selectedIds.contains(action.id)) action,
    ];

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
            _BannerCarousel(banners: widget.banners),
          if (widget.banners.isNotEmpty) const SizedBox(height: 16),
          Row(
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
          ),
          const SizedBox(height: 4),
          if (selected.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                localizations.quickMenuEmpty,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final action in selected)
                  _QuickMenuChip(
                    label: action.label,
                    onTap: () => _runQuickAction(context, action),
                  ),
              ],
            ),
        ],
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
      _pageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 2.0,
      child: ClipRRect(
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
                  onTap: banner.url.isEmpty
                      ? null
                      : () async {
                          await openMasiroContentLink(context, banner.url);
                        },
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

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/bloc/global/user/user_state.dart';
import 'package:masiro/data/repository/model/profile.dart';
import 'package:masiro/data/repository/profile_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/home_revisit_notifier.dart';
import 'package:masiro/misc/image_cache.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/responsive.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/scroll_reset_notifier.dart';
import 'package:masiro/misc/sign_in_notifier.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:masiro/ui/widgets/site_features.dart';

class NavBar extends StatefulWidget {
  const NavBar({super.key});

  @override
  State<NavBar> createState() => _NavBarState();
}

class _NavBarState extends State<NavBar> {
  DateTime? _lastTapAt;
  int? _lastTapIndex;

  /// 同一 tab 在 300ms 内点两次才算双击。
  bool _isDoubleTap(int index) {
    final now = DateTime.now();
    final isDouble = _lastTapIndex == index &&
        _lastTapAt != null &&
        now.difference(_lastTapAt!).inMilliseconds < 300;
    _lastTapAt = isDouble ? null : now;
    _lastTapIndex = index;
    return isDouble;
  }

  void _onDestinationSelected(index) {
    // 双击已选中的 tab：回到顶部，已在顶部则刷新。
    final current = _calculateSelectedIndex(context);
    if (current == index) {
      if (!_isDoubleTap(index)) {
        return; // 单击已选中的 tab 不做任何事
      }
      final key = switch (index) {
        0 => 'home',
        1 => 'forum',
        2 => 'favorites',
        _ => 'more',
      };
      ScrollResetNotifier.instance.trigger(key);
      return;
    }
    switch (index) {
      case 0:
        context.go(RoutePath.home);
        notifyHomeRevisited();
      case 1:
        context.go(RoutePath.forum);
      case 2:
        context.go(RoutePath.favorites);
      case 3:
        context.go(RoutePath.more);
    }
  }

  int? _calculateSelectedIndex(BuildContext context) {
    final String location = GoRouterState.of(context).uri.path;
    if (location.startsWith(RoutePath.home)) {
      return 0;
    }
    if (location.startsWith(RoutePath.forum)) {
      return 1;
    }
    if (location.startsWith(RoutePath.favorites)) {
      return 2;
    }
    if (location.startsWith(RoutePath.more)) {
      return 3;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    // 横屏/大屏用左侧导航栏，竖屏用底部导航。
    return isDesktop || isWideLayout(context)
        ? buildNavigationRail(context)
        : buildNavigationBar(context);
  }

  Widget buildNavigationRail(BuildContext context) {
    final localizations = context.localizations();
    // 所有大屏（桌面 / 平板横屏）统一：让第一个图标与右侧标题下沿对齐，
    // 不再对桌面单独做垂直居中，否则 Windows 上会顶到最上面。
    return SafeArea(
      bottom: false,
      right: false,
      child: Column(
        mainAxisSize: MainAxisSize.max,
        children: [
          SizedBox(
            height: 64,
            child: Center(
              child: BlocBuilder<UserBloc, UserState>(
                builder: (context, state) {
                  final userId = state.currentUser?.userId;
                  return _NavProfileAvatar(
                    key: ValueKey<int?>(userId),
                    userId: userId,
                  );
                },
              ),
            ),
          ),
          Expanded(
            child: NavigationRail(
            destinations: [
              NavigationRailDestination(
                icon: const Icon(Icons.receipt_long_outlined),
                selectedIcon: const Icon(Icons.receipt_long),
                label: Text(localizations.home),
              ),
              NavigationRailDestination(
                icon: const Icon(Icons.forum_outlined),
                selectedIcon: const Icon(Icons.forum),
                label: Text(localizations.forum),
              ),
              NavigationRailDestination(
                icon: const Icon(Icons.favorite_outline_outlined),
                selectedIcon: const Icon(Icons.favorite),
                label: Text(localizations.favorites),
              ),
              NavigationRailDestination(
                icon: const Icon(Icons.more_horiz_rounded),
                selectedIcon: const Icon(Icons.more_horiz_rounded),
                label: Text(localizations.more),
              ),
            ],
            labelType: NavigationRailLabelType.all,
              selectedIndex: _calculateSelectedIndex(context),
              onDestinationSelected: _onDestinationSelected,
              trailing: railShowsSiteFeatures(context)
                  ? Column(
                      children: [
                        _RailAction(
                          icon: Icons.emoji_events_outlined,
                          label: localizations.siteRanking,
                          onTap: () => showRankingMenu(context),
                        ),
                        _RailAction(
                          icon: Icons.casino_outlined,
                          label: localizations.siteGacha,
                          onTap: () => showGachaMenu(context),
                        ),
                      ],
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget buildNavigationBar(BuildContext context) {
    final localizations = context.localizations();
    return NavigationBar(
      onDestinationSelected: _onDestinationSelected,
      selectedIndex: _calculateSelectedIndex(context) ?? 0,
      destinations: [
        NavigationDestination(
          icon: const Icon(Icons.receipt_long_outlined),
          selectedIcon: const Icon(Icons.receipt_long),
          label: localizations.home,
        ),
        NavigationDestination(
          icon: const Icon(Icons.forum_outlined),
          selectedIcon: const Icon(Icons.forum),
          label: localizations.forum,
        ),
        NavigationDestination(
          icon: const Icon(Icons.favorite_outline_outlined),
          selectedIcon: const Icon(Icons.favorite),
          label: localizations.favorites,
        ),
        NavigationDestination(
          icon: const Icon(Icons.more_horiz_rounded),
          selectedIcon: const Icon(Icons.more_horiz_rounded),
          label: localizations.more,
        ),
      ],
    );
  }
}

/// 导航栏里的站点功能入口：外观与导航项一致，点击弹出菜单而不是切换页面。
class _RailAction extends StatelessWidget {
  const _RailAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: 72,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              Icon(icon, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavProfileAvatar extends StatefulWidget {
  const _NavProfileAvatar({super.key, this.userId});

  final int? userId;

  @override
  State<_NavProfileAvatar> createState() => _NavProfileAvatarState();
}

class _NavProfileAvatarState extends State<_NavProfileAvatar> {
  Profile? _profile;

  @override
  void initState() {
    super.initState();
    profileVersion.addListener(_onProfileChanged);
    _loadProfile();
  }

  @override
  void dispose() {
    profileVersion.removeListener(_onProfileChanged);
    super.dispose();
  }

  void _onProfileChanged() {
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    if (widget.userId == null) {
      if (mounted) {
        setState(() => _profile = null);
      }
      return;
    }
    try {
      var profile = await getIt<ProfileRepository>().getProfile();
      if (profile.id != widget.userId) {
        profile = await getIt<ProfileRepository>().refreshProfile();
      }
      if (!mounted || profile.id != widget.userId) {
        return;
      }
      setState(() => _profile = profile);
    } catch (_) {
      // 头像只是导航入口的装饰，资料暂时拿不到时保留默认头像。
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasUser = widget.userId != null;
    final currentAvatar = _profile?.avatar ?? '';
    final avatar = (hasUser && currentAvatar.isNotEmpty
            ? currentAvatar
            : MasiroUrl.defaultAvatar)
        .toUrl();
    return Tooltip(
      message: Localizations.localeOf(context)
              .languageCode
              .startsWith('zh')
          ? '个人主页'
          : 'Profile',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: hasUser ? () => context.push(RoutePath.userCenter) : null,
        child: ClipOval(
          child: CachedImage(
            width: 40,
            height: 40,
            url: avatar,
                  cacheKind: ImageCacheKind.avatar,
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
  }
}

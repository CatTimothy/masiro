import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/screen/settings/settings_screen_bloc.dart';
import 'package:masiro/bloc/screen/settings/settings_screen_event.dart';
import 'package:masiro/bloc/screen/settings/settings_screen_state.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/responsive.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/scroll_reset_notifier.dart';
import 'package:masiro/misc/sign_in_notifier.dart';
import 'package:masiro/ui/screens/more/about_card.dart';
import 'package:masiro/ui/screens/more/accounts_card.dart';
import 'package:masiro/ui/screens/more/logout_card.dart';
import 'package:masiro/ui/screens/more/profile_card.dart';
import 'package:masiro/ui/screens/more/sign_in_card.dart';

/// 底栏「更多」页：账号相关操作，以及通往「设置」的入口。
///
/// 主题、日志等偏好项都在 [RoutePath.settings] 指向的设置页里。
class MoreScreen extends StatefulWidget {
  const MoreScreen({super.key});

  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  final _refreshController = EasyRefreshController();
  final _scrollController = ScrollController();
  SettingsScreenBloc? _bloc;

  @override
  void initState() {
    super.initState();
    ScrollResetNotifier.instance.register('more', _onDoubleTap);
    signInVersion.addListener(_onSignInFinished);
    profileVersion.addListener(_onSignInFinished);
  }

  void _onSignInFinished() {
    _bloc?.add(SettingsScreenProfileRefreshed());
  }

  @override
  void dispose() {
    signInVersion.removeListener(_onSignInFinished);
    profileVersion.removeListener(_onSignInFinished);
    ScrollResetNotifier.instance.unregister('more');
    _refreshController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// 双击「更多」：不在顶部回顶部，已在顶部刷新账号信息。
  void _onDoubleTap() {
    if (_scrollController.hasClients && _scrollController.offset > 0) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
      return;
    }
    _refreshController.callRefresh();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      child: SafeArea(
        child: BlocProvider<SettingsScreenBloc>(
          create: (_) {
            final bloc = SettingsScreenBloc()
              ..add(SettingsScreenInitialized())
              ..add(SettingsScreenProfileRequested());
            _bloc = bloc;
            return bloc;
          },
          child: BlocBuilder<SettingsScreenBloc, SettingsScreenState>(
            builder: (context, state) {
              return buildScreen(context, state);
            },
          ),
        ),
      ),
    );
  }

  Widget buildScreen(BuildContext context, SettingsScreenState state) {
    final bloc = context.read<SettingsScreenBloc>();
    const spacing = 20.0;

    return EasyRefresh(
      controller: _refreshController,
      header: classicHeader(context),
      onRefresh: () async {
        bloc.add(SettingsScreenProfileRefreshed());
      },
      // 手机横屏：保持两列；平板/桌面这种真正的大屏：竖排单列并居中。
      child: isBigScreen(context)
          ? LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                controller: _scrollController,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 24,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ProfileCard(
                              profile: state.profile,
                              onAvatarTap: () =>
                                  context.push(RoutePath.userCenter),
                            ),
                            const SizedBox(height: spacing),
                            const SignInCard(),
                            const AccountsCard(),
                            const SiteFeaturesCard(),
                            const SettingsEntryCard(),
                            const AboutCard(),
                            const SizedBox(height: 20),
                            const LogoutCard(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          : isWideLayout(context)
          ? LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                controller: _scrollController,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1100),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                flex: 4,
                                child: ProfileCard(
                                  profile: state.profile,
                                  onAvatarTap: () =>
                                      context.push(RoutePath.userCenter),
                                ),
                              ),
                              const SizedBox(width: 20),
                              const Expanded(
                                flex: 6,
                                child: Column(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Column(
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(child: SignInCard()),
                                            SizedBox(width: 12),
                                            Expanded(child: AccountsCard()),
                                          ],
                                        ),
                                        SizedBox(height: 12),
                                        SiteFeaturesRow(),
                                        SizedBox(height: 12),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: SettingsEntryCard(),
                                            ),
                                            SizedBox(width: 12),
                                            Expanded(child: AboutCard()),
                                          ],
                                        ),
                                      ],
                                    ),
                                    LogoutCard(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          : ListView(
              controller: _scrollController,
              padding: const EdgeInsets.all(20),
              children: [
                ProfileCard(
                  profile: state.profile,
                  onAvatarTap: () => context.push(RoutePath.userCenter),
                ),
                const SizedBox(height: spacing),
                const SignInCard(),
                const AccountsCard(),
                const SiteFeaturesCard(),
                const SettingsEntryCard(),
                const AboutCard(),
                const SizedBox(height: 20),
                const LogoutCard(),
              ],
            ),
    );
  }
}

/// 竖屏/大屏竖向：折叠的站点功能入口。
class SiteFeaturesCard extends StatefulWidget {
  const SiteFeaturesCard({super.key});

  @override
  State<SiteFeaturesCard> createState() => _SiteFeaturesCardState();
}

class _SiteFeaturesCardState extends State<SiteFeaturesCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.hardEdge,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: const Icon(Icons.widgets_outlined),
            title: const Text('站点功能'),
            trailing: Icon(
              _expanded
                  ? Icons.expand_less_rounded
                  : Icons.expand_more_rounded,
            ),
            onTap: () => setState(() => _expanded = !_expanded),
          ),
          if (_expanded) ...[
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.emoji_events_outlined),
              title: const Text('排行榜'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _showRankingMenu(context),
            ),
            const Divider(height: 1, indent: 20, endIndent: 20),
            ListTile(
              leading: const Icon(Icons.casino_outlined),
              title: const Text('扭蛋'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _showGachaMenu(context),
            ),
          ],
        ],
      ),
    );
  }
}

/// 手机横屏分支：两张独立入口卡片，和设置/关于保持同一卡片风格。
class SiteFeaturesRow extends StatelessWidget {
  const SiteFeaturesRow({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Card(
            clipBehavior: Clip.hardEdge,
            child: Stack(
              children: [
                ListTile(
                  contentPadding: const EdgeInsets.only(left: 16, right: 16),
                  minLeadingWidth: 40,
                  horizontalTitleGap: 16,
                  leading: const Icon(Icons.emoji_events_outlined),
                  title: const Text(
                    '排行榜',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => _showRankingMenu(context),
                ),
                const Positioned(
                  right: 16,
                  top: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: Icon(Icons.chevron_right_rounded),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Card(
            clipBehavior: Clip.hardEdge,
            child: Stack(
              children: [
                ListTile(
                  contentPadding: const EdgeInsets.only(left: 16, right: 16),
                  minLeadingWidth: 40,
                  horizontalTitleGap: 16,
                  leading: const Icon(Icons.casino_outlined),
                  title: const Text(
                    '扭蛋',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => _showGachaMenu(context),
                ),
                const Positioned(
                  right: 16,
                  top: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: Icon(Icons.chevron_right_rounded),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

Future<void> _showRankingMenu(BuildContext context) async {
  const items = <_SiteFeatureItem>[
    _SiteFeatureItem('小说排行', '${RoutePath.ranking}?type=novel'),
    _SiteFeatureItem('论坛排行', '${RoutePath.ranking}?type=forum'),
    _SiteFeatureItem('翻译排行', '${RoutePath.ranking}?type=translator'),
    _SiteFeatureItem('作者排行', '${RoutePath.ranking}?type=author'),
    _SiteFeatureItem('爱抖露榜', '${RoutePath.ranking}?type=idol'),
    _SiteFeatureItem('土豪榜', '${RoutePath.ranking}?type=tycoon'),
    _SiteFeatureItem('负豪榜', '${RoutePath.ranking}?type=negative'),
    _SiteFeatureItem('战斗榜', '${RoutePath.ranking}?type=battle'),
  ];
  await _showSiteFeatureMenu(context, title: '排行榜', items: items);
}

Future<void> _showGachaMenu(BuildContext context) async {
  const items = <_SiteFeatureItem>[
    _SiteFeatureItem('蛋池', RoutePath.gacha),
    _SiteFeatureItem('扭蛋记录', RoutePath.gachaRecords),
    _SiteFeatureItem('祈愿池', RoutePath.wishing),
    _SiteFeatureItem('祈愿记录', RoutePath.wishingRecords),
    _SiteFeatureItem('道具商城', '${RoutePath.shop}?type=item'),
    _SiteFeatureItem('样式商城', '${RoutePath.shop}?type=style'),
  ];
  await _showSiteFeatureMenu(context, title: '扭蛋', items: items);
}

Future<void> _showSiteFeatureMenu(
  BuildContext context, {
  required String title,
  required List<_SiteFeatureItem> items,
}) async {
  final selected = await showModalBottomSheet<_SiteFeatureItem>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (sheetContext) {
      return SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Text(
                title,
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
            ),
            for (final item in items)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text(item.label),
                onTap: () => Navigator.of(sheetContext).pop(item),
              ),
          ],
        ),
      );
    },
  );
  if (selected != null && context.mounted) {
    await context.push(selected.target);
  }
}

class _SiteFeatureItem {
  const _SiteFeatureItem(this.label, this.target);

  final String label;
  final String target;
}

/// 通往设置页的入口。
class SettingsEntryCard extends StatelessWidget {
  const SettingsEntryCard({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();

    return Card(
      clipBehavior: Clip.hardEdge,
      child: ListTile(
        onTap: () => context.push(RoutePath.settings),
        leading: const Icon(Icons.settings_outlined),
        title: Text(localizations.settings),
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}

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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _bloc?.add(SettingsScreenProfileRefreshed());
    });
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
                const SettingsEntryCard(),
                const AboutCard(),
                const SizedBox(height: 20),
                const LogoutCard(),
              ],
            ),
    );
  }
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

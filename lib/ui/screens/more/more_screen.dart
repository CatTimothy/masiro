import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/screen/settings/settings_screen_bloc.dart';
import 'package:masiro/bloc/screen/settings/settings_screen_event.dart';
import 'package:masiro/bloc/screen/settings/settings_screen_state.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/router.dart';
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
  @override
  Widget build(BuildContext context) {
    return Material(
      child: SafeArea(
        child: BlocProvider<SettingsScreenBloc>(
          create: (_) => SettingsScreenBloc()
            ..add(SettingsScreenInitialized())
            ..add(SettingsScreenProfileRequested()),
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
      header: classicHeader(context),
      onRefresh: () async {
        bloc.add(SettingsScreenProfileRefreshed());
      },
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ProfileCard(profile: state.profile),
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

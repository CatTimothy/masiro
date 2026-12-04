import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/bloc/global/user/user_state.dart';
import 'package:masiro/bloc/screen/settings/settings_screen_bloc.dart';
import 'package:masiro/bloc/screen/settings/settings_screen_event.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/time.dart';
import 'package:masiro/misc/toast.dart';

class SignInCard extends StatelessWidget {
  const SignInCard({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final userBloc = context.read<UserBloc>();
    final settingsScreenBloc = context.read<SettingsScreenBloc>();

    return BlocBuilder<UserBloc, UserState>(
      builder: (context, state) {
        final lastSignInTime = state.currentUser?.lastSignInTime ?? 0;
        final hasSignedIn = isTimestampToday(lastSignInTime);

        return Card(
          clipBehavior: Clip.hardEdge,
          child: ListTile(
            onTap: hasSignedIn
                ? null
                : () => _signIn(context, userBloc, settingsScreenBloc),
            leading: hasSignedIn
                ? const Icon(Icons.lightbulb_rounded)
                : const Icon(Icons.lightbulb_outline_rounded),
            // 横屏两列时卡片变窄，标题强制单行，避免「今日已打/卡」换行。
            title: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                hasSignedIn ? localizations.hasSignedIn : localizations.signIn,
                maxLines: 1,
                softWrap: false,
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _signIn(
    BuildContext context,
    UserBloc userBloc,
    SettingsScreenBloc settingsScreenBloc,
  ) async {
    try {
      final msg = await userBloc.signIn();
      settingsScreenBloc.add(SettingsScreenProfileRefreshed());
      if (context.mounted) {
        msg.toast();
      }
    } catch (e) {
      if (context.mounted) {
        toFailure(e).localizedMessage(context.localizations()).toast();
      }
    }
  }
}

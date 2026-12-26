import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/bloc/global/user/user_state.dart';
import 'package:masiro/bloc/screen/settings/settings_screen_bloc.dart';
import 'package:masiro/bloc/screen/settings/settings_screen_event.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/cookie.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/router.dart';

class AccountsCard extends StatelessWidget {
  const AccountsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();

    return Card(
      clipBehavior: Clip.hardEdge,
      child: ListTile(
        leading: const Icon(Icons.compare_arrows_rounded),
        title: Text(localizations.switchAccounts),
        onTap: () => _switchAccounts(context),
      ),
    );
  }

  void _switchAccounts(BuildContext context) {
    final settingsScreenBloc = context.read<SettingsScreenBloc>();
    showDialog(
      context: context,
      builder: (context) {
        return _AccountsDialog(settingsScreenBloc: settingsScreenBloc);
      },
    );
  }
}

class _AccountsDialog extends StatefulWidget {
  final SettingsScreenBloc settingsScreenBloc;

  const _AccountsDialog({required this.settingsScreenBloc});

  @override
  State<_AccountsDialog> createState() => _AccountsDialogState();
}

class _AccountsDialogState extends State<_AccountsDialog> {
  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final colorScheme = context.colorScheme();

    return BlocBuilder<UserBloc, UserState>(
      builder: (context, state) {
        final userBloc = context.read<UserBloc>();
        final settingsScreenBloc = widget.settingsScreenBloc;

        final userList = state.userList;
        final currentUser = state.currentUser;

        return AlertDialog(
          title: Text(localizations.switchAccounts),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: userList.map((user) {
              final isActive = currentUser?.userId == user.userId;
              final activeIcon = Icon(
                Icons.check_circle_outline_rounded,
                color: colorScheme.primary,
              );
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: Text(
                  user.userName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(user.userId.toString()),
                trailing: SizedBox(
                  width: 60,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 24,
                        child: isActive ? Center(child: activeIcon) : null,
                      ),
                      IconButton(
                        constraints: const BoxConstraints.tightFor(
                          width: 36,
                          height: 36,
                        ),
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                        tooltip: localizations.deleteAccount,
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () async {
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            title: Text(localizations.deleteAccount),
                            content: Text(user.userName),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(false),
                                child: Text(localizations.cancel),
                              ),
                              TextButton(
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(true),
                                child: Text(localizations.deleteAccount),
                              ),
                            ],
                          ),
                        );
                        if (confirmed != true) {
                          return;
                        }
                        await userBloc.deleteUser(user.userId);
                        settingsScreenBloc
                            .add(SettingsScreenProfileRequested());
                      },
                      ),
                    ],
                  ),
                ),
                onTap: () async {
                  await userBloc.switchCurrentUser(user.userId);
                  // 等 cookie jar 落位后再拉资料，否则可能仍带旧账号 cookie。
                  await Future<void>.delayed(const Duration(milliseconds: 300));
                  settingsScreenBloc.add(SettingsScreenProfileRequested());
                  settingsScreenBloc.add(SettingsScreenProfileRefreshed());
                  if (!context.mounted) {
                    return;
                  }
                  context.pop();
                },
              );
            }).toList(),
          ),
          actions: [
            TextButton(
              child: Text(localizations.cancel),
              onPressed: () => context.pop(),
            ),
            TextButton(
              child: Text(localizations.addAnAccount),
              onPressed: () async {
                if (isMobilePhone) {
                  await clearWebviewCookies();
                }
                if (!context.mounted) {
                  return;
                }
                context.go(RoutePath.login);
              },
            ),
          ],
        );
      },
    );
  }
}

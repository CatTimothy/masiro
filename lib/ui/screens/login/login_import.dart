import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/bloc/global/user/user_event.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/ui/screens/settings/backup_import_dialog.dart';

/// 登录页导入本地备份后，把账号灌回当前会话并进入主界面。
Future<void> importBackupOnLogin(BuildContext context) async {
  final ok = await showBackupImportDialog(context);
  if (!ok || !context.mounted) {
    return;
  }
  try {
    await getIt<UserRepository>().activateImportedAccount();
  } catch (error) {
    getIt<Logger>().e('activateImportedAccount failed', error: error);
  }
  if (!context.mounted) {
    return;
  }
  context.read<UserBloc>().add(UserInitialized());
  context.localizations().backupActivated.toast();
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(RoutePath.favorites);
  }
}

import 'package:masiro/data/database/entity/current_cookie_entity.dart';
import 'package:masiro/data/database/entity/user_entity.dart';

/// 还原远端账号数据时，本机与远端账号 Cookie 的合并结果。
class LoginRestorePlan {
  const LoginRestorePlan({required this.users, required this.current});

  final List<UserEntity> users;
  final CurrentCookieEntity? current;
}

/// 在“保留本机可用登录”前提下决定账号列表和当前账号。
///
/// 备份本身始终包含所有登录 Cookie；这里只处理还原阶段是否使用它们。
/// [usableLocalUserIds] 是通过站点校验确认本机仍可用的账号。
LoginRestorePlan planLoginRestore({
  required List<UserEntity> remoteUsers,
  required CurrentCookieEntity? remoteCurrent,
  required List<UserEntity> localUsers,
  required CurrentCookieEntity? localCurrent,
  required Set<int> usableLocalUserIds,
  required bool restoreLoginCookies,
}) {
  final localById = <int, UserEntity>{
    for (final user in localUsers) user.userId: user,
  };
  // 关闭“还原登录 Cookie”时，本机已有账号的 Cookie 全部视为受保护，且
  // 远端账号即使没有本地对应项也不带入登录状态。
  final protectedIds = restoreLoginCookies
      ? usableLocalUserIds
      : localById.keys.toSet();

  final merged = <int, UserEntity>{};
  for (final remote in remoteUsers) {
    final local = localById[remote.userId];
    if (local != null && protectedIds.contains(remote.userId)) {
      merged[remote.userId] = remote.copyWith(cookieList: local.cookieList);
    } else if (restoreLoginCookies) {
      merged[remote.userId] = remote;
    } else {
      // 不还原登录状态：保留账号资料，但不把备份里的 Cookie 带进来。
      merged[remote.userId] = remote.copyWith(
        cookieList: const <KeyValuePair>[],
      );
    }
  }

  // 本机仍有可用登录、但远端列表没有的账号也保留，避免“还原一次就把
  // 另一台设备上仍有效的登录删掉”。关闭还原时同样不删除本机账号。
  for (final local in localUsers) {
    if (protectedIds.contains(local.userId) &&
        !merged.containsKey(local.userId)) {
      merged[local.userId] = local;
    }
  }

  CurrentCookieEntity? current;
  final localCurrentId = localCurrent?.userId;
  final keepLocalCurrent = localCurrent != null &&
      protectedIds.contains(localCurrentId) &&
      merged.containsKey(localCurrentId);
  if (keepLocalCurrent) {
    current = localCurrent;
  } else if (remoteCurrent != null) {
    final remoteCurrentId = remoteCurrent.userId;
    final mergedUser = merged[remoteCurrentId];
    if (mergedUser != null) {
      final useRemoteCookies = restoreLoginCookies &&
          !protectedIds.contains(remoteCurrentId);
      current = CurrentCookieEntity(
        userId: remoteCurrentId,
        cookieList: useRemoteCookies
            ? remoteCurrent.cookieList
            : mergedUser.cookieList,
      );
    }
  }

  return LoginRestorePlan(
    users: merged.values.toList(),
    current: current,
  );
}

import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/database/entity/current_cookie_entity.dart';
import 'package:masiro/data/database/entity/user_entity.dart';
import 'package:masiro/data/sync/login_cookie_restore.dart';

UserEntity _user(int id, String name, String cookie) {
  return UserEntity(
    userId: id,
    userName: name,
    cookieList: <KeyValuePair>[keyValuePair('session', cookie)],
  );
}

CurrentCookieEntity _current(int id, String cookie) {
  return CurrentCookieEntity(
    userId: id,
    cookieList: <KeyValuePair>[keyValuePair('session', cookie)],
  );
}

void main() {
  group('planLoginRestore', () {
    test('keeps usable local cookies instead of overwriting with remote', () {
      final remoteUser = _user(1, 'remote-name', 'remote');
      final localUser = _user(1, 'local-name', 'local');
      final plan = planLoginRestore(
        remoteUsers: <UserEntity>[remoteUser],
        remoteCurrent: _current(1, 'remote-current'),
        localUsers: <UserEntity>[localUser],
        localCurrent: _current(1, 'local-current'),
        usableLocalUserIds: <int>{1},
        restoreLoginCookies: true,
      );
      expect(plan.users.single.userName, 'remote-name');
      expect(plan.users.single.cookieList.single.value, 'local');
      expect(plan.current?.cookieList.single.value, 'local-current');
    });

    test('uses remote login for a local account whose cookie is not usable', () {
      final plan = planLoginRestore(
        remoteUsers: <UserEntity>[_user(2, 'remote', 'remote')],
        remoteCurrent: _current(2, 'remote-current'),
        localUsers: <UserEntity>[_user(2, 'local', 'stale')],
        localCurrent: _current(2, 'stale-current'),
        usableLocalUserIds: const <int>{},
        restoreLoginCookies: true,
      );
      expect(plan.users.single.cookieList.single.value, 'remote');
      expect(plan.current?.cookieList.single.value, 'remote-current');
    });

    test('keeps usable local accounts missing from the remote snapshot', () {
      final plan = planLoginRestore(
        remoteUsers: <UserEntity>[_user(1, 'remote', 'remote')],
        remoteCurrent: _current(1, 'remote-current'),
        localUsers: <UserEntity>[
          _user(1, 'local', 'remote'),
          _user(2, 'local-only', 'still-valid'),
        ],
        localCurrent: _current(1, 'local-current'),
        usableLocalUserIds: <int>{1, 2},
        restoreLoginCookies: true,
      );
      expect(plan.users.map((user) => user.userId), containsAll(<int>[1, 2]));
      expect(plan.current?.userId, 1);
      expect(plan.current?.cookieList.single.value, 'local-current');
    });

    test('disabled restore never imports remote cookies', () {
      final plan = planLoginRestore(
        remoteUsers: <UserEntity>[
          _user(1, 'remote', 'remote'),
          _user(3, 'new-remote', 'new-remote'),
        ],
        remoteCurrent: _current(3, 'new-remote-current'),
        localUsers: <UserEntity>[_user(1, 'local', 'local')],
        localCurrent: _current(1, 'local-current'),
        usableLocalUserIds: const <int>{},
        restoreLoginCookies: false,
      );
      expect(plan.users.firstWhere((user) => user.userId == 1).cookieList.single.value, 'local');
      expect(plan.users.firstWhere((user) => user.userId == 3).cookieList, isEmpty);
      expect(plan.current?.userId, 1);
      expect(plan.current?.cookieList.single.value, 'local-current');
    });
  });
}

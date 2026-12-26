import 'package:injectable/injectable.dart';
import 'package:isar/isar.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/database/entity/current_cookie_entity.dart';
import 'package:masiro/data/database/entity/user_entity.dart';
import 'package:masiro/data/database/json/json_store.dart';
import 'package:masiro/data/sync/sync_events.dart';
import 'package:masiro/data/sync/sync_types.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/platform.dart';

@singleton
class UserDao {
  Isar get _isar => getIt<Isar>();

  Future<void> _cookieWriteChain = Future<void>.value();
  final Set<int> _loggedOwnerMismatch = <int>{};

  JsonStore get _json => JsonStore.instance;

  Future<UserEntity?> getUser(int userId) async {
    if (isOhos) {
      return _json.getUser(userId);
    }
    return _isar.userEntitys.filter().userIdEqualTo(userId).findFirst();
  }

  Future<Id> putUser(UserEntity entity, {bool notifySync = true}) async {
    if (isOhos) {
      final id = await _json.putUser(entity);
      if (notifySync) {
        SyncEvents.instance.categoryChanged(SyncCategory.accounts);
      }
      return id;
    }
    final id = await _isar.writeTxn(() async {
      return _isar.userEntitys.put(entity);
    });
    if (notifySync) {
      SyncEvents.instance.categoryChanged(SyncCategory.accounts);
    }
    return id;
  }

  Future<bool> deleteUser(int userId) async {
    if (isOhos) {
      final deleted = await _json.deleteUser(userId);
      SyncEvents.instance.categoryChanged(SyncCategory.accounts);
      return deleted;
    }
    final deleted = await _isar.writeTxn(() async {
      return _isar.userEntitys.delete(userId);
    });
    SyncEvents.instance.categoryChanged(SyncCategory.accounts);
    return deleted;
  }

  Future<List<UserEntity>> getUserList() async {
    if (isOhos) {
      return _json.getUserList();
    }
    return _isar.userEntitys.where().findAll();
  }

  Future<UserEntity?> getCurrentUser() async {
    final currentCookie = await getCurrentCookie();
    if (currentCookie == null) {
      return null;
    }
    return getUser(currentCookie.userId);
  }


  Future<CurrentCookieEntity?> getCurrentCookie() async {
    if (isOhos) {
      return _json.getCurrentCookie();
    }
    return _isar.currentCookieEntitys.where().limit(1).findFirst();
  }

  Future<Id> putCurrentCookie(
    CurrentCookieEntity entity, {
    bool notifySync = true,
  }) {
    return _enqueueCookieWrite(
      () => _putCurrentCookieUnlocked(entity, notifySync: notifySync),
    );
  }

  Future<Id> _putCurrentCookieUnlocked(
    CurrentCookieEntity entity, {
    bool notifySync = true,
  }) async {
    if (isOhos) {
      final id = await _json.putCurrentCookie(entity);
      if (notifySync) {
        SyncEvents.instance.categoryChanged(SyncCategory.accounts);
      }
      return id;
    }
    final currentCookie = await getCurrentCookie();
    final id = await _isar.writeTxn(() async {
      return _isar.currentCookieEntitys.put(
        entity.copyWith(
          id: currentCookie?.id ?? entity.id,
        ),
      );
    });
    if (notifySync) {
      SyncEvents.instance.categoryChanged(SyncCategory.accounts);
    }
    return id;
  }

  Future<void> clearCurrentCookie() {
    return _enqueueCookieWrite(_clearCurrentCookieUnlocked);
  }

  Future<void> _clearCurrentCookieUnlocked() async {
    if (isOhos) {
      return _json.clearCurrentCookie();
    }
    return _isar.writeTxn(() async {
      return _isar.currentCookieEntitys.clear();
    });
  }

  /// 切换当前账号时，把“读取目标账号 + 清空当前 Cookie + 写入目标 Cookie”
  /// 放在同一个 Cookie 写队列动作里，避免旧账号响应或目标账号旧响应
  /// 在读取和目标写入之间插进来。
  Future<bool> switchCurrentCookie(int userId) {
    return _enqueueCookieWrite(() async {
      final targetUser = await getUser(userId);
      if (targetUser == null) {
        return false;
      }
      await _clearCurrentCookieUnlocked();
      await _putCurrentCookieUnlocked(
        CurrentCookieEntity(
          userId: userId,
          cookieList: targetUser.cookieList,
        ),
      );
      return true;
    });
  }

  Future<String?> getCurrentUserCookie(String key) async {
    if (isOhos) {
      return _json.getCurrentUserCookie(key);
    }
    final currentCookie = await getCurrentCookie();
    return currentCookie?.cookieList
        .where((item) => item.key == key)
        .firstOrNull
        ?.value;
  }

  /// 按 CookieJar 所属账号读取 Cookie。请求切账号后，旧请求仍命中旧 jar。
  Future<String?> getAccountCookie(int? ownerUserId, String key) async {
    if (ownerUserId == null || ownerUserId == defaultUserId) {
      return getCurrentUserCookie(key);
    }
    final currentCookie = await getCurrentCookie();
    if (currentCookie?.userId == ownerUserId) {
      return getCurrentUserCookie(key);
    }
    final user = await getUser(ownerUserId);
    return user?.cookieList
        .where((item) => item.key == key)
        .firstOrNull
        ?.value;
  }

  /// 把 CookieJar 的写入固定落到它所属的账号。
  ///
  /// 切换账号时旧账号仍有请求在途；如果旧请求的响应继续调用
  /// putCurrentUserCookie，就会把旧账号 Cookie 写进当前新账号，导致
  /// 多个账号一起掉登录。这里按 jar 所属 userId 定向写入。
  Future<void> putAccountCookie(
    int? ownerUserId,
    String key,
    String? value, {
    bool notifySync = true,
  }) {
    return _enqueueCookieWrite(
      () => _putAccountCookieUnlocked(
        ownerUserId,
        key,
        value,
        notifySync: notifySync,
      ),
    );
  }

  Future<T> _enqueueCookieWrite<T>(Future<T> Function() action) {
    final next = _cookieWriteChain.then((_) => action());
    _cookieWriteChain = next.then<void>(
      (_) {},
      onError: (Object _) {},
    );
    return next;
  }

  Future<void> _putAccountCookieUnlocked(
    int? ownerUserId,
    String key,
    String? value, {
    bool notifySync = true,
  }) async {
    if (ownerUserId == null || ownerUserId == defaultUserId) {
      return _putCurrentUserCookieUnlocked(
        key,
        value,
        notifySync: notifySync,
      );
    }
    final currentCookie = await getCurrentCookie();
    if (currentCookie?.userId == ownerUserId) {
      return _putCurrentUserCookieUnlocked(
        key,
        value,
        notifySync: notifySync,
      );
    }
    if (_loggedOwnerMismatch.add(ownerUserId)) {
      getIt<Logger>().i(
        'cookie write for old account owner=$ownerUserId '
        'current=${currentCookie?.userId}',
      );
    }
    final user = await getUser(ownerUserId);
    if (user == null) {
      return;
    }
    final filteredCookies =
        user.cookieList.where((item) => item.key != key).toList();
    if (value != null) {
      filteredCookies.add(keyValuePair(key, value));
    }
    await putUser(
      user.copyWith(cookieList: filteredCookies),
      notifySync: notifySync,
    );
  }

  Future<void> putCurrentUserCookie(
    String key,
    String? value, {
    bool notifySync = true,
  }) {
    return _enqueueCookieWrite(
      () => _putCurrentUserCookieUnlocked(
        key,
        value,
        notifySync: notifySync,
      ),
    );
  }

  Future<void> _putCurrentUserCookieUnlocked(
    String key,
    String? value, {
    bool notifySync = true,
  }) async {
    if (isOhos) {
      await _json.putCurrentUserCookie(key, value);
      if (notifySync) {
        SyncEvents.instance.categoryChanged(SyncCategory.accounts);
      }
      return;
    }
    final currentCookie = await getCurrentCookie();
    final cookies = currentCookie?.cookieList ?? [];
    final filteredCookies = cookies.where((item) => item.key != key).toList();

    if (value != null) {
      filteredCookies.add(keyValuePair(key, value));
    }

    final updatedCurrentCookie = CurrentCookieEntity(
      id: currentCookie?.id ?? Isar.autoIncrement,
      userId: currentCookie?.userId ?? defaultUserId,
      cookieList: filteredCookies,
    );

    final currentUser = await getUser(updatedCurrentCookie.userId);

    await _isar.writeTxn(() async {
      await _isar.currentCookieEntitys.put(updatedCurrentCookie);

      if (currentUser != null) {
        await _isar.userEntitys.put(
          currentUser.copyWith(cookieList: filteredCookies),
        );
      }
    });
    if (notifySync) {
      SyncEvents.instance.categoryChanged(SyncCategory.accounts);
    }
  }
}

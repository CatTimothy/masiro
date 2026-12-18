import 'package:injectable/injectable.dart';
import 'package:isar/isar.dart';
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

  JsonStore get _json => JsonStore.instance;

  Future<UserEntity?> getUser(int userId) async {
    if (isOhos) {
      return _json.getUser(userId);
    }
    return _isar.userEntitys.filter().userIdEqualTo(userId).findFirst();
  }

  Future<Id> putUser(UserEntity entity) async {
    if (isOhos) {
      final id = await _json.putUser(entity);
      SyncEvents.instance.categoryChanged(SyncCategory.accounts);
      return id;
    }
    final id = await _isar.writeTxn(() async {
      return _isar.userEntitys.put(entity);
    });
    SyncEvents.instance.categoryChanged(SyncCategory.accounts);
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

  Future<Id> putCurrentCookie(CurrentCookieEntity entity) async {
    if (isOhos) {
      final id = await _json.putCurrentCookie(entity);
      SyncEvents.instance.categoryChanged(SyncCategory.accounts);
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
    SyncEvents.instance.categoryChanged(SyncCategory.accounts);
    return id;
  }

  Future<void> clearCurrentCookie() async {
    if (isOhos) {
      return _json.clearCurrentCookie();
    }
    return _isar.writeTxn(() async {
      return _isar.currentCookieEntitys.clear();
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

  Future<void> putCurrentUserCookie(String key, String? value) async {
    if (isOhos) {
      await _json.putCurrentUserCookie(key, value);
      SyncEvents.instance.categoryChanged(SyncCategory.accounts);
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
    SyncEvents.instance.categoryChanged(SyncCategory.accounts);
  }
}

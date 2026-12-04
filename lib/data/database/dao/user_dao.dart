import 'package:injectable/injectable.dart';
import 'package:isar/isar.dart';
import 'package:masiro/data/database/entity/current_cookie_entity.dart';
import 'package:masiro/data/database/json/json_store.dart';
import 'package:masiro/data/database/entity/user_entity.dart';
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
      return _json.putUser(entity);
    }
    return _isar.writeTxn(() async {
      return _isar.userEntitys.put(entity);
    });
  }

  Future<bool> deleteUser(int userId) async {
    if (isOhos) {
      return _json.deleteUser(userId);
    }
    return _isar.writeTxn(() async {
      return _isar.userEntitys.delete(userId);
    });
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
      return _json.putCurrentCookie(entity);
    }
    final currentCookie = await getCurrentCookie();
    return _isar.writeTxn(() async {
      return _isar.currentCookieEntitys.put(
        entity.copyWith(
          id: currentCookie?.id ?? entity.id,
        ),
      );
    });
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
      return _json.putCurrentUserCookie(key, value);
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
  }
}

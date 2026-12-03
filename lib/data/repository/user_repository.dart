import 'package:cookie_jar/cookie_jar.dart';
import 'package:injectable/injectable.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/database/dao/user_dao.dart';
import 'package:masiro/data/database/entity/current_cookie_entity.dart';
import 'package:masiro/data/database/entity/user_entity.dart';
import 'package:masiro/data/repository/adapter/user_entity_adapter.dart';
import 'package:masiro/data/network/masiro_api.dart';
import 'package:masiro/data/repository/model/user.dart';
import 'package:masiro/data/repository/profile_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/cookie.dart';
import 'package:masiro/misc/url.dart';

@lazySingleton
class UserRepository {
  final _logger = getIt<Logger>();
  final _userDao = getIt<UserDao>();
  final _profileRepository = getIt<ProfileRepository>();

  Future<bool> deleteUser(int userId) async {
    return _userDao.deleteUser(userId);
  }

  Future<List<User>> getUserList() async {
    final entityList = await _userDao.getUserList();
    return entityList.map((entity) => userEntityToModel(entity)).toList();
  }

  Future<User?> getCurrentUser() async {
    final entity = await _userDao.getCurrentUser();
    if (entity == null) {
      return null;
    }
    return userEntityToModel(entity);
  }

  Future<void> setCurrentUserLastSignInTime(int lastSignInTime) async {
    final entity = await _userDao.getCurrentUser();
    if (entity == null) {
      return;
    }
    await _userDao.putUser(entity.copyWith(lastSignInTime: lastSignInTime));
  }

  Future<void> clearCurrentCookie() async {
    return _userDao.clearCurrentCookie();
  }

  /// 依次切换每个已登录账号并请求一页，站点会自动完成签到。
  ///
  /// 结束后切回原来的账号。返回成功签到的账号数。
  Future<int> signInAllAccounts() async {
    final users = await getUserList();
    if (users.isEmpty) {
      return 0;
    }
    final currentCookie = await _userDao.getCurrentCookie();
    final originalUserId = currentCookie?.userId;
    var signed = 0;
    for (final user in users) {
      try {
        await switchCurrentUser(user.userId);
        // 任意页面都会触发送到服务端的自动签到。
        await MasiroApi.fetchPlain('https://masiro.me/admin');
        signed++;
        _logger.i('auto sign-in ok: user ${user.userId}');
      } catch (e) {
        _logger.w('sign in failed for user ${user.userId}: $e');
      }
    }
    if (originalUserId != null) {
      await switchCurrentUser(originalUserId);
    }
    return signed;
  }

  Future<void> switchCurrentUser(int userId) async {
    final targetUser = await _userDao.getUser(userId);
    if (targetUser == null) {
      _logger.w('''The target user $userId doesn't exist.''');
      return;
    }

    // 同一个 key 可能残留多条（不同账号都写过），只保留最后一条，
    // 否则请求会带上两份 session，服务端仍按旧账号处理。
    final uniqueCookies = <String, KeyValuePair>{};
    for (final cookie in targetUser.cookieList) {
      uniqueCookies[cookie.key] = cookie;
    }

    await _userDao.clearCurrentCookie();
    await _userDao.putCurrentCookie(
      CurrentCookieEntity(
        userId: userId,
        cookieList: uniqueCookies.values.toList(),
      ),
    );
    await resetCookieManager();
    // 资料缓存跟着账号变，否则更多页仍显示上一个账号。
    getIt<ProfileRepository>().clearCache();
    _logger.i('switched current user to $userId');
    try {
      final cookies = await getCookies();
      _logger.i(
        'cookies after switch: ${cookies.length} · '
        '${cookies.map((c) => '${c.name}=${c.value.length}').join(',')}',
      );
      final profile = await _profileRepository.refreshProfile();
      _logger.i('profile after switch: ${profile.name}');
    } catch (e) {
      _logger.w('profile probe after switch failed: $e');
    }
  }

  /// Sets the [cookies] as the current cookies to be used by `dio` requests.
  /// Also, requests and saves the current user information into the database.
  Future<void> saveCurrentCookieAndUser(List<Cookie> cookies) async {
    await _userDao.clearCurrentCookie();
    await resetCookieManager();

    // The `cookieJar.saveFromResponse` method will insert a new
    // `CurrentCookieEntity` with a default `userId` of `-1` into the database.
    final cookieJar = await getCookieJar();
    await cookieJar.saveFromResponse(Uri.parse(MasiroUrl.baseUrl), cookies);

    final currentCookie = await _userDao.getCurrentCookie();
    if (currentCookie == null) {
      _logger.w('''The current cookie entity doesn't exist.''');
      return;
    }

    final profile = await _profileRepository.refreshProfile();
    final userId = profile.id;
    final userName = profile.name;
    final currentUser = await _userDao.getUser(userId) ??
        UserEntity(
          userId: userId,
          userName: userName,
        );
    await _userDao.putUser(
      currentUser.copyWith(
        cookieList: currentCookie.cookieList,
      ),
    );
    await _userDao.putCurrentCookie(currentCookie.copyWith(userId: userId));
  }
}

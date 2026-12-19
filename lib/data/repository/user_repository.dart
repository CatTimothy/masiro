import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/database/dao/user_dao.dart';
import 'package:masiro/data/database/entity/current_cookie_entity.dart';
import 'package:masiro/data/database/entity/user_entity.dart';
import 'package:masiro/data/repository/adapter/user_entity_adapter.dart';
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

  /// 是否还有账号今天没签到（有账号没签就返回 true）。
  Future<bool> needSignInToday() async {
    final users = await _userDao.getUserList();
    if (users.isEmpty) {
      return false;
    }
    final now = DateTime.now();
    // lastSignInTime 与 isTimestampToday 都用毫秒。
    final startOfDay =
        DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
    for (final user in users) {
      _logger.i(
        'sign-in state: user=${user.userId} '
        'lastSignInTime=${user.lastSignInTime} startOfDay=$startOfDay',
      );
    }
    return users.any((user) => user.lastSignInTime < startOfDay);
  }

  /// 对每个已登录账号各请求一次 /admin（站点加载任意页面即签到）。
  ///
  /// 用独立的 Dio + Cookie 头，不碰全局 cookie jar，
  /// 避免影响「切换账号」的行为。
  Future<int> signInAllAccounts() async {
    final users = await _userDao.getUserList();
    if (users.isEmpty) {
      return 0;
    }
    // 必须带上和主 Dio 一致的 UA，否则会被 Cloudflare 判成机器人返回 403。
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        followRedirects: false,
        headers: const {
          'User-Agent': 'Mozilla/5.0 (X11; Linux x86_64; rv:129.0) '
              'Gecko/20100101 Firefox/129.0',
          'Accept':
              'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        },
        validateStatus: (status) =>
            status != null && status >= 200 && status < 400,
      ),
    );
    var signed = 0;
    for (final user in users) {
      final cookieHeader = user.cookieList
          .map((cookie) => '${cookie.key}=${cookie.value}')
          .join('; ');
      try {
        await dio.get<void>(
          'https://masiro.me/admin',
          options: Options(headers: {'Cookie': cookieHeader}),
        );
        signed++;
        // 记录签到时间，更多页的「签到」按钮据此显示已打卡。
        final now = DateTime.now().millisecondsSinceEpoch;
        await _userDao.putUser(user.copyWith(lastSignInTime: now));
        _logger.i('auto sign-in ok: user ${user.userId}');
      } catch (e) {
        _logger.w('auto sign-in failed: user ${user.userId} $e');
      }
    }
    return signed;
  }

  Future<void> switchCurrentUser(int userId) async {
    final targetUser = await _userDao.getUser(userId);
    if (targetUser == null) {
      _logger.w('''The target user $userId doesn't exist.''');
      return;
    }

    await _userDao.clearCurrentCookie();
    await _userDao.putCurrentCookie(
      CurrentCookieEntity(
        userId: userId,
        cookieList: targetUser.cookieList,
      ),
    );
    await resetCookieManager();
    // 资料缓存跟着账号变，否则更多页仍显示上一个账号。
    getIt<ProfileRepository>().clearCache();
  }

  /// 导入备份后调用：把数据库里「当前账号」的 cookie 重新灌进 dio，
  /// 这样不用再走一次网页登录也能直接使用。
  Future<bool> activateImportedAccount() async {
    final currentCookie = await _userDao.getCurrentCookie();
    if (currentCookie == null || currentCookie.cookieList.isEmpty) {
      return false;
    }
    final cookies = <Cookie>[];
    final validPairs = <KeyValuePair>[];
    var invalidCount = 0;
    for (final pair in currentCookie.cookieList) {
      try {
        cookies.add(Cookie(pair.key, pair.value));
        validPairs.add(pair);
      } catch (_) {
        invalidCount++;
      }
    }
    if (invalidCount > 0) {
      _logger.w(
        'activateImportedAccount: skipped invalid cookies count=$invalidCount',
      );
    }
    // 先清掉上一账号的 cookie，再只灌入格式合法的项。非法值来自旧备份/
    // 其他平台快照，不能让整次账号恢复直接抛异常。
    await resetCookieManager();
    if (cookies.isEmpty) {
      await _userDao.putCurrentCookie(
        currentCookie.copyWith(cookieList: const <KeyValuePair>[]),
      );
      getIt<ProfileRepository>().clearCache();
      return false;
    }
    final cookieJar = await getCookieJar();
    await cookieJar.saveFromResponse(
      Uri.parse(MasiroUrl.baseUrl),
      cookies,
    );
    // saveFromResponse 会写一条 userId=-1 的当前账号，这里把导入的 id 写回去
    await _userDao.putCurrentCookie(
      currentCookie.copyWith(cookieList: validPairs),
    );
    getIt<ProfileRepository>().clearCache();
    return true;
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

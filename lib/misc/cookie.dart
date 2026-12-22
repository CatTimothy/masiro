import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:masiro/data/database/dao/user_dao.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/cookie_storage.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/webview_cookies.dart';

/// Creates a `Cookie` from the [cookieObject]
Cookie fromCookieObject(Map<String, dynamic> cookieObject) {
  final cookie = Cookie(cookieObject['name'], cookieObject['value']);

  if (cookieObject.containsKey('expires')) {
    final ms = (cookieObject['expires'] as num).floor() * 1000;
    cookie.expires = DateTime.fromMillisecondsSinceEpoch(ms);
  }

  if (cookieObject.containsKey('domain')) {
    cookie.domain = cookieObject['domain'] as String;
  }

  if (cookieObject.containsKey('path')) {
    cookie.path = cookieObject['path'] as String;
  }

  cookie.secure = (cookieObject['secure'] as bool?) ?? false;

  cookie.httpOnly = (cookieObject['httpOnly'] as bool?) ?? false;

  if (cookieObject.containsKey('sameSite')) {
    final sameSite = cookieObject['sameSite'] as String;
    cookie.sameSite = switch (sameSite.toLowerCase()) {
      'lax' => SameSite.lax,
      'none' => SameSite.none,
      'strict' => SameSite.strict,
      _ => throw const HttpException(
          'SameSite value should be one of Lax, Strict or None.',
        )
    };
  }

  return cookie;
}

PersistCookieJar? _cookieJar;

/// 一个账号自己的 CookieJar。后台按账号检查消息时使用，不切换当前账号，
/// 也不会碰主界面正在使用的 Cookie。
Future<PersistCookieJar> getCookieJarForAccount(
  int userId, {
  bool readOnly = false,
}) async {
  return PersistCookieJar(
    storage: CookieStorage(
      cookieWriter: readOnly
          ? (String key, String? value) async {}
          : (String key, String? value) => getIt<UserDao>().putAccountCookie(
                userId,
                key,
                value,
                notifySync: false,
              ),
      cookieReader: (key) => getIt<UserDao>().getAccountCookie(userId, key),
    ),
  );
}

/// Returns the default cooke jar.
/// This function should be called after `get_it` has been initialized.
Future<PersistCookieJar> getCookieJar({bool forceNewInstance = false}) async {
  if (_cookieJar != null && !forceNewInstance) {
    return _cookieJar!;
  }
  // 创建时就固定这个 jar 的归属账号。切账号后再到达的旧请求响应，
  // 仍然写回旧账号，不能污染当前账号。
  final ownerUserId = (await getIt<UserDao>().getCurrentCookie())?.userId;
  _cookieJar = PersistCookieJar(
    storage: CookieStorage(
      cookieWriter: (key, value) => getIt<UserDao>().putAccountCookie(
        ownerUserId,
        key,
        value,
        notifySync: false,
      ),
      cookieReader: (key) => getIt<UserDao>().getAccountCookie(
        ownerUserId,
        key,
      ),
    ),
  );
  return _cookieJar!;
}

/// Returns local persisted cookies.
///
/// If the current account entry lost its CookieJar storage items (old import
/// bug), recover them from the matching account in the user list. A normal
/// logout deletes both the current entry and the user, so this does not
/// resurrect an explicitly logged-out account.
Future<List<Cookie>> getCookies() async {
  var cookieJar = await getCookieJar();
  final cookies = await cookieJar.loadForRequest(Uri.parse(MasiroUrl.baseUrl));
  if (cookies.isNotEmpty) {
    return cookies;
  }
  final current = await getIt<UserDao>().getCurrentCookie();
  if (current == null || current.cookieList.isNotEmpty) {
    return cookies;
  }
  final owner = await getIt<UserDao>().getUser(current.userId);
  if (owner == null || owner.cookieList.isEmpty) {
    return cookies;
  }
  await getIt<UserDao>().putCurrentCookie(
    current.copyWith(cookieList: owner.cookieList),
  );
  await resetCookieManager();
  cookieJar = await getCookieJar();
  return cookieJar.loadForRequest(Uri.parse(MasiroUrl.baseUrl));
}

/// Deletes all instances of `CookieManager` from `dio.interceptors`,
/// and then adds a new `CookieManager` to `dio.interceptors`.
/// This function should be called after `get_it` has been initialized.
Future<void> resetCookieManager() async {
  final dio = getIt<Dio>();
  final cookieJar = await getCookieJar(forceNewInstance: true);
  final cookieManager = CookieManager(cookieJar);
  dio.interceptors.removeWhere((interceptor) => interceptor is CookieManager);
  dio.interceptors.add(cookieManager);
}

/// Deletes account-related webview cookies, preserving Cloudflare challenge
/// state (Harmony uses its native ArkWeb channel).
Future<void> clearWebviewCookies() {
  return clearWebViewCookiesForLogin();
}

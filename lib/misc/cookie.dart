import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:masiro/data/database/dao/user_dao.dart';
import 'package:masiro/data/network/cloudflare_challenge.dart';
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

/// 当前账号正在使用的 Cloudflare 凭证。
Future<String?> loadCloudflareClearance() async {
  final cookieJar = await getCookieJar();
  final cookies = await cookieJar.loadForRequest(Uri.parse(MasiroUrl.baseUrl));
  for (final cookie in cookies) {
    if (cookie.name == cloudflareClearanceName) {
      return cookie.value;
    }
  }
  return null;
}

/// 把新的 Cloudflare 凭证写给所有账号。
///
/// 凭证绑定 UA 和 IP，与账号无关；只写当前账号的话，其它账号的后台
/// 消息检查仍会被拦截。
Future<void> storeCloudflareClearance(String clearance) async {
  await replaceClearance(await getCookieJar(), clearance);
  final userDao = getIt<UserDao>();
  final currentUserId = (await userDao.getCurrentCookie())?.userId;
  for (final user in await userDao.getUserList()) {
    if (user.userId != currentUserId) {
      await replaceClearance(
        await getCookieJarForAccount(user.userId),
        clearance,
      );
    }
  }
}

/// 用 [clearance] 替换 [cookieJar] 里的旧凭证，保留其它 Cookie。
Future<void> replaceClearance(CookieJar cookieJar, String clearance) async {
  final uri = Uri.parse(MasiroUrl.baseUrl);
  // 必须先读一次：PersistCookieJar 保存时直接写回内存内容，新建的 jar
  // 不先加载就保存会清掉登录 Cookie。
  final existing = await cookieJar.loadForRequest(uri);
  final expired = [
    for (final cookie in existing)
      if (cookie.name == cloudflareClearanceName)
        Cookie(cookie.name, '')
          ..domain = cookie.domain
          ..path = cookie.path
          ..expires = DateTime.fromMillisecondsSinceEpoch(0),
  ];
  await cookieJar.saveFromResponse(uri, [
    ...expired,
    Cookie(cloudflareClearanceName, clearance)..secure = true,
  ]);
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

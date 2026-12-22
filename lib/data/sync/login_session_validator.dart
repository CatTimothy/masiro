import 'dart:io';

import 'package:dio/dio.dart';
import 'package:masiro/data/database/entity/current_cookie_entity.dart';
import 'package:masiro/data/database/entity/user_entity.dart';
import 'package:masiro/data/network/account_http_client.dart';
import 'package:masiro/misc/cookie.dart';
import 'package:masiro/misc/url.dart';

typedef LoginCookieProbe = Future<bool> Function(
  int userId,
  String cookieHeader,
);

/// 校验本机某个账号的 Cookie 是否还能访问登录态接口。
///
/// 只在 WebDAV 还原账号数据时调用，不经过全局 CookieManager，所以不会
/// 改写响应里的 Set-Cookie。无法确定结果（网络错误、系统风控页等）时返回
/// 可用，宁可保留本机登录也不做有风险的覆盖。
class LoginSessionValidator {
  LoginSessionValidator({LoginCookieProbe? probe}) : _customProbe = probe;

  final LoginCookieProbe? _customProbe;

  Future<Set<int>> usableUserIds({
    required List<UserEntity> users,
    required CurrentCookieEntity? current,
  }) async {
    final ids = <int>{
      for (final user in users) user.userId,
      if (current != null) current.userId,
    };
    final usable = <int>{};
    for (final id in ids) {
      final header = await _cookieHeader(id);
      if (header == null || header.isEmpty) {
        continue;
      }
      final ok = _customProbe != null
          ? await _customProbe!(id, header)
          : await _defaultProbe(header);
      if (ok) {
        usable.add(id);
      }
    }
    return usable;
  }

  Future<String?> _cookieHeader(int userId) async {
    try {
      final jar = await getCookieJarForAccount(userId, readOnly: true);
      final cookies = await jar.loadForRequest(Uri.parse(MasiroUrl.baseUrl));
      if (cookies.isEmpty) {
        return null;
      }
      return cookies
          .map((cookie) => '${cookie.name}=${cookie.value}')
          .join('; ');
    } catch (_) {
      return null;
    }
  }

  Future<bool> _defaultProbe(String cookieHeader) async {
    final dio = Dio(
      BaseOptions(
        baseUrl: MasiroUrl.baseUrl,
        connectTimeout: const Duration(seconds: 6),
        sendTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 6),
        followRedirects: false,
        headers: <String, dynamic>{
          'User-Agent': masiroAccountUserAgent,
          'Cookie': cookieHeader,
        },
        validateStatus: (status) =>
            status != null && status < HttpStatus.internalServerError,
      ),
    );
    try {
      final response = await dio.get<dynamic>(
        'admin/myNotice',
        options: Options(
          headers: <String, dynamic>{
            'Referer': MasiroUrl.adminUrl,
            'X-Requested-With': 'XMLHttpRequest',
            'Accept': 'application/json, text/javascript, */*; q=0.01',
            'Cache-Control': 'no-cache',
          },
        ),
      );
      final status = response.statusCode ?? 0;
      final data = response.data;
      if (status == HttpStatus.ok) {
        if (data is Map) {
          final code = data['code'];
          return code == 1 || code == '1';
        }
        // 登录有效时这里应为 JSON；HTML 登录页/跳转页视为失效。
        return false;
      }
      if (status >= 300 && status < 400) {
        return false;
      }
    } catch (_) {
      // 网络/系统风控/超时等无法证明本机已经失效，按可用处理。
      return true;
    } finally {
      dio.close(force: true);
    }
    return true;
  }
}

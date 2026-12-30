import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:masiro/misc/cookie.dart';
import 'package:masiro/misc/site_user_agent.dart';
import 'package:masiro/misc/url.dart';

/// 创建一个只属于 [userId] 的网络客户端。
///
/// 后台通知任务用来按账号直接请求站点，不改变「当前账号」，也不复用主 Isolate
/// 的全局 CookieManager。
Future<Dio> createAccountDio(int userId) async {
  final cookieJar = await getCookieJarForAccount(userId);
  final dio = Dio(
    BaseOptions(
      baseUrl: MasiroUrl.baseUrl,
      connectTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
      followRedirects: false,
      headers: <String, dynamic>{
        'User-Agent': siteUserAgent,
      },
      validateStatus: (status) =>
          status != null && status >= 200 && status < 400,
    ),
  );
  dio.interceptors.add(CookieManager(cookieJar));
  return dio;
}

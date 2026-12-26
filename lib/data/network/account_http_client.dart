import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:masiro/misc/cookie.dart';
import 'package:masiro/misc/url.dart';

/// 与主 Dio 保持一致；站点对 Cloudflare 的 User-Agent 比较敏感。
const String masiroAccountUserAgent =
    'Mozilla/5.0 (X11; Linux x86_64; rv:129.0) Gecko/20100101 Firefox/129.0';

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
      headers: const <String, dynamic>{
        'User-Agent': masiroAccountUserAgent,
      },
      validateStatus: (status) =>
          status != null && status >= 200 && status < 400,
    ),
  );
  dio.interceptors.add(CookieManager(cookieJar));
  return dio;
}

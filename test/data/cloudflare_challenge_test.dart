import 'dart:async';
import 'dart:typed_data';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/cloudflare_challenge.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/model/failure.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/cookie.dart';
import 'package:masiro/misc/cookie_storage.dart';
import 'package:masiro/misc/site_user_agent.dart';
import 'package:masiro/misc/url.dart';

final _site = Uri.parse(MasiroUrl.baseUrl);

/// 只有带着 [accepted] 凭证的请求才放行，其余返回 Cloudflare 验证。
class _FakeSite implements HttpClientAdapter {
  String? accepted;
  bool plainForbidden = false;
  final cookieHeaders = <String?>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final cookie = options.headers['cookie'] as String?;
    cookieHeaders.add(cookie);
    if (plainForbidden) {
      return ResponseBody.fromString('denied', 403);
    }
    if (accepted != null && clearanceFromCookieHeader(cookie) == accepted) {
      return ResponseBody.fromString('ok', 200);
    }
    return ResponseBody.fromString(
      'Just a moment...',
      403,
      headers: {
        'cf-mitigated': ['challenge'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _FakeSite site;
  late CookieJar jar;
  late CloudflareRecovery recovery;
  late Dio dio;
  late DateTime now;
  var opened = 0;

  setUp(() async {
    opened = 0;
    now = DateTime(2026);
    site = _FakeSite();
    jar = CookieJar();
    await jar.saveFromResponse(_site, [
      Cookie('session', 's'),
      Cookie(cloudflareClearanceName, 'old'),
    ]);
    recovery = CloudflareRecovery(
      loadClearance: () async => clearanceFromCookieHeader(
        CookieManager.getCookies(await jar.loadForRequest(_site)),
      ),
      storeClearance: (value) => replaceClearance(jar, value),
      now: () => now,
    );
    dio = Dio(BaseOptions(baseUrl: MasiroUrl.baseUrl))
      ..httpClientAdapter = site;
    dio.interceptors
      ..add(CloudflareChallengeInterceptor(dio: dio, recovery: recovery))
      ..add(CookieManager(jar));
  });

  void solveWith(String? clearance) {
    recovery.verifier = (_, __) async {
      opened++;
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return CloudflareVerifyResult(clearance);
    };
  }

  Future<Failure> failureOf(Future<Object?> request) async {
    try {
      await request;
    } catch (error) {
      return toFailure(error);
    }
    fail('expected the request to fail');
  }

  test('验证通过后用新凭证重试，且不再带旧凭证', () async {
    site.accepted = 'new';
    solveWith('new');

    final response = await dio.get<String>('admin/novelView');

    expect(response.data, 'ok');
    expect(site.cookieHeaders, hasLength(2));
    expect(site.cookieHeaders.last, contains('cf_clearance=new'));
    expect(site.cookieHeaders.last, contains('session=s'));
    expect(site.cookieHeaders.last, isNot(contains('old')));
  });

  test('并发失败的请求共用一个验证页', () async {
    site.accepted = 'new';
    solveWith('new');

    final responses = await Future.wait([
      for (var i = 0; i < 5; i++) dio.get<String>('admin/page$i'),
    ]);

    expect(responses.map((r) => r.data), everyElement('ok'));
    expect(opened, 1);
  });

  test('validateStatus 放行 403 时同样能恢复', () async {
    site.accepted = 'new';
    solveWith('new');

    final response = await dio.get<String>(
      'admin/novelView',
      options: Options(validateStatus: (status) => status! < 500),
    );

    expect(response.data, 'ok');
  });

  test('写请求触发验证但不自动重放', () async {
    site.accepted = 'new';
    solveWith('new');

    final failure = await failureOf(dio.post<String>('admin/pay'));

    expect(failure.type, FailureType.cloudflareChallenge);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(opened, 1);
    expect(site.cookieHeaders, hasLength(1));
  });

  test('新凭证仍被拦截时进入冷却，不反复弹出验证页', () async {
    solveWith('new');
    final first = await failureOf(dio.get<String>('admin/a'));
    solveWith('newer');
    final second = await failureOf(dio.get<String>('admin/b'));

    expect(first.type, FailureType.cloudflareChallenge);
    expect(second.type, FailureType.cloudflareChallenge);
    expect(opened, 1);

    now = now.add(CloudflareRecovery.ineffectiveCooldown);
    site.accepted = 'newer';
    expect((await dio.get<String>('admin/c')).data, 'ok');
    expect(opened, 2);
  });

  test('用户关闭验证页后短暂冷却', () async {
    recovery.verifier = (_, __) async {
      opened++;
      return null;
    };
    await failureOf(dio.get<String>('admin/a'));
    await failureOf(dio.get<String>('admin/b'));
    expect(opened, 1);

    now = now.add(CloudflareRecovery.cancelCooldown);
    await failureOf(dio.get<String>('admin/c'));
    expect(opened, 2);
  });

  test('不在前台时不打开验证页', () async {
    solveWith('new');
    recovery.canVerify = () => false;

    final failure = await failureOf(dio.get<String>('admin/a'));

    expect(failure.type, FailureType.cloudflareChallenge);
    expect(opened, 0);
  });

  test('站点自己的 403 仍归类为没有权限', () async {
    site.plainForbidden = true;
    solveWith('new');

    final failure = await failureOf(dio.get<String>('admin/a'));

    expect(failure.type, FailureType.forbidden);
    expect(opened, 0);
  });

  test('带副作用或接口类请求在首页完成验证', () {
    RequestOptions get(String path, {Map<String, dynamic>? headers}) =>
        RequestOptions(
          baseUrl: MasiroUrl.baseUrl,
          path: path,
          headers: headers,
        );
    final admin = Uri.parse(MasiroUrl.adminUrl);

    expect(
      cloudflareVerifyUri(get('admin/novelReading?cid=1')).path,
      '/admin/novelReading',
    );
    expect(cloudflareVerifyUri(get(MasiroUrl.logout)), admin);
    expect(cloudflareVerifyUri(get('admin/collectNovel?_token=x')), admin);
    expect(
      cloudflareVerifyUri(
        get('admin/collectNovel', headers: {'X-Requested-With': 'x'}),
      ),
      admin,
    );
  });

  test('新建的持久化 jar 替换凭证时保留登录 Cookie', () async {
    final storage = <String, String>{};
    PersistCookieJar createJar() => PersistCookieJar(
          storage: CookieStorage(
            cookieReader: (key) async => storage[key],
            cookieWriter: (key, value) async {
              value == null ? storage.remove(key) : storage[key] = value;
            },
          ),
        );
    await createJar().saveFromResponse(_site, [
      Cookie('session', 's'),
      Cookie(cloudflareClearanceName, 'old'),
      Cookie(cloudflareClearanceName, 'old-domain')
        ..domain = '.masiro.me'
        ..path = '/',
    ]);

    await replaceClearance(createJar(), 'new');

    final cookies = await createJar().loadForRequest(_site);
    expect(
      cookies.map((cookie) => '${cookie.name}=${cookie.value}'),
      unorderedEquals(['session=s', 'cf_clearance=new']),
    );
  });

  test('WebView UA 同时用于桌面与移动版请求', () {
    addTearDown(() => debugSetWebViewUserAgent(null));
    expect(siteUserAgent, desktopFirefoxUserAgent);
    expect(siteMobileUserAgent, mobileChromeUserAgent);

    debugSetWebViewUserAgent('webview');
    expect(siteUserAgent, 'webview');
    expect(siteMobileUserAgent, 'webview');
  });
}

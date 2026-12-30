import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:masiro/misc/url.dart';

const cloudflareClearanceName = 'cf_clearance';

const _retriedKey = 'cloudflareRetried';

/// Cloudflare 拦截请求并要求验证时会带 `cf-mitigated: challenge`。
/// 站点自己的 403（真正的权限不足）没有这个响应头。
bool isCloudflareChallenge(Response<dynamic>? response) {
  return response?.headers.value('cf-mitigated')?.trim().toLowerCase() ==
      'challenge';
}

/// 用户完成验证页后的结果；[clearance] 为 null 表示没有拿到新的凭证。
class CloudflareVerifyResult {
  const CloudflareVerifyResult(this.clearance);

  final String? clearance;
}

/// 打开验证页。返回 null 表示用户主动关闭。
typedef CloudflareVerifier = Future<CloudflareVerifyResult?> Function(
  Uri uri,
  String? staleClearance,
);

/// 协调 Cloudflare 验证：同一时间只打开一个验证页，其它请求共用结果。
class CloudflareRecovery {
  CloudflareRecovery({
    required this.loadClearance,
    required this.storeClearance,
    DateTime Function() now = DateTime.now,
  }) : _now = now;

  static const cancelCooldown = Duration(seconds: 30);
  static const ineffectiveCooldown = Duration(minutes: 10);

  final Future<String?> Function() loadClearance;
  final Future<void> Function(String clearance) storeClearance;
  final DateTime Function() _now;

  /// 由 UI 层在启动后注册；未注册（后台、桌面等）时不尝试恢复。
  CloudflareVerifier? verifier;

  /// 当前能否弹出验证页，例如应用是否在前台。
  bool Function() canVerify = () => true;

  Future<bool>? _inFlight;
  DateTime? _blockedUntil;

  /// 返回 true 表示已有新的凭证，可以重试原请求。
  Future<bool> recover(Uri uri, String? staleClearance) async {
    final current = await loadClearance();
    if (current != null && current != staleClearance) {
      // 请求发出后，别的请求已经完成了验证。
      return true;
    }
    final inFlight = _inFlight;
    if (inFlight != null) {
      return inFlight;
    }
    final verify = verifier;
    final blockedUntil = _blockedUntil;
    if (verify == null ||
        !canVerify() ||
        (blockedUntil != null && _now().isBefore(blockedUntil))) {
      return false;
    }
    final run = _verify(verify, uri, staleClearance);
    _inFlight = run;
    try {
      return await run;
    } finally {
      _inFlight = null;
    }
  }

  Future<bool> _verify(
    CloudflareVerifier verify,
    Uri uri,
    String? staleClearance,
  ) async {
    final result = await verify(uri, staleClearance);
    if (result == null) {
      _block(cancelCooldown);
      return false;
    }
    final clearance = result.clearance;
    if (clearance == null || clearance == staleClearance) {
      markIneffective();
      return false;
    }
    await storeClearance(clearance);
    return true;
  }

  /// 带着新凭证仍被拦截时调用，避免反复弹出没有用的验证页。
  void markIneffective() => _block(ineffectiveCooldown);

  void _block(Duration duration) => _blockedUntil = _now().add(duration);
}

/// 识别 Cloudflare 验证，完成后自动重试一次读取请求。
///
/// 写请求（POST 等）只触发验证、不自动重放：调用方大多有自己的超时，
/// 用户可能已经看到失败并手动重试，重放会造成重复评论或重复扣费。
class CloudflareChallengeInterceptor extends Interceptor {
  CloudflareChallengeInterceptor({
    required Dio dio,
    required CloudflareRecovery recovery,
    void Function(String message)? log,
  })  : _dio = dio,
        _recovery = recovery,
        _log = log;

  final Dio _dio;
  final CloudflareRecovery _recovery;
  final void Function(String message)? _log;

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    // 部分接口的 validateStatus 放行 4xx，拦截响应会走到这里。
    if (!_shouldHandle(response)) {
      handler.next(response);
      return;
    }
    try {
      final retried = await _recoverAndRetry(response.requestOptions);
      handler.resolve(retried ?? response);
    } on DioException catch (error) {
      handler.reject(error);
    }
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (!_shouldHandle(err.response)) {
      handler.next(err);
      return;
    }
    try {
      final retried = await _recoverAndRetry(err.requestOptions);
      if (retried == null) {
        handler.next(err);
      } else {
        handler.resolve(retried);
      }
    } on DioException catch (error) {
      handler.next(error);
    }
  }

  bool _shouldHandle(Response<dynamic>? response) {
    if (response == null || !isCloudflareChallenge(response)) {
      return false;
    }
    final options = response.requestOptions;
    if (options.uri.host != Uri.parse(MasiroUrl.baseUrl).host) {
      return false;
    }
    if (options.extra[_retriedKey] == true) {
      _log?.call('cloudflare: still challenged after verification');
      _recovery.markIneffective();
      return false;
    }
    _log?.call('cloudflare: challenge ${options.method} ${options.uri.path}');
    return true;
  }

  Future<Response<dynamic>?> _recoverAndRetry(RequestOptions options) async {
    final recovering = _recover(options);
    if (options.method.toUpperCase() != 'GET') {
      unawaited(recovering);
      return null;
    }
    if (!await recovering) {
      return null;
    }
    // CookieManager 会把已有 Cookie 头与 jar 合并；不清掉会同时带上旧凭证。
    options.headers.remove(HttpHeaders.cookieHeader);
    options.extra[_retriedKey] = true;
    return _dio.fetch<dynamic>(options);
  }

  Future<bool> _recover(RequestOptions options) async {
    try {
      return await _recovery.recover(
        cloudflareVerifyUri(options),
        clearanceFromCookieHeader(
          options.headers[HttpHeaders.cookieHeader] as String?,
        ),
      );
    } catch (error) {
      _log?.call('cloudflare: verification failed: $error');
      return false;
    }
  }
}

/// 选择在验证页里打开的地址。
///
/// 规则可能只针对某些路径，所以普通页面直接打开原地址；接口请求和带
/// 副作用的 GET（退出登录、带 `_token` 的操作）改开首页。
Uri cloudflareVerifyUri(RequestOptions options) {
  final uri = options.uri;
  final isPage = options.method.toUpperCase() == 'GET' &&
      !options.headers.containsKey('X-Requested-With') &&
      !uri.path.endsWith(MasiroUrl.logout) &&
      !uri.queryParameters.containsKey('_token');
  return isPage ? uri : Uri.parse(MasiroUrl.adminUrl);
}

String? clearanceFromCookieHeader(String? header) {
  for (final item in (header ?? '').split(';')) {
    final pair = item.trim();
    if (pair.startsWith('$cloudflareClearanceName=')) {
      return pair.substring(cloudflareClearanceName.length + 1);
    }
  }
  return null;
}

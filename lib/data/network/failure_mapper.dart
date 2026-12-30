import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:masiro/data/network/cloudflare_challenge.dart';
import 'package:masiro/data/repository/model/failure.dart';

/// 把任意异常归一化为 [Failure]，供 Bloc 直接放进错误状态。
///
/// 这里只做分类，不产生任何用户可见文案；文案由 UI 层按语言渲染
/// （见 `lib/misc/failure_message.dart`）。
Failure toFailure(Object error) {
  if (error is Failure) {
    return error;
  }
  if (error is DioException) {
    return _fromDioException(error);
  }
  if (error is TimeoutException) {
    return Failure(FailureType.timeout, cause: error);
  }
  // `package:html` 解析失败与 int 转换失败都会抛 FormatException，
  // 在本项目语境下基本等价于「站点结构变了」。
  if (error is FormatException) {
    return Failure(FailureType.parse, cause: error);
  }
  return Failure(FailureType.unknown, cause: error);
}

Failure _fromDioException(DioException exception) {
  switch (exception.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
      return Failure(FailureType.timeout, cause: exception);
    case DioExceptionType.badCertificate:
    case DioExceptionType.connectionError:
      return Failure(FailureType.network, cause: exception);
    case DioExceptionType.badResponse:
      if (isCloudflareChallenge(exception.response)) {
        return Failure(
          FailureType.cloudflareChallenge,
          statusCode: exception.response?.statusCode,
          cause: exception,
        );
      }
      return _fromStatusCode(exception.response?.statusCode, cause: exception);
    case DioExceptionType.cancel:
      return Failure(FailureType.unknown, cause: exception);
    case DioExceptionType.unknown:
      // Dio 会把不少底层网络异常包装成 unknown，这里按内层类型再分一次。
      final inner = exception.error;
      if (inner is SocketException || inner is HandshakeException) {
        return Failure(FailureType.network, cause: exception);
      }
      return Failure(FailureType.unknown, cause: exception);
    // 鸿蒙构建用的 dio 更新（5.11）新增了 transformTimeout，这里兜底；
    // 本地/CI 的 dio 5.6 已覆盖全部枚举，该 default 不可达，故忽略告警。
    // ignore: unreachable_switch_default
    default:
      return Failure(FailureType.unknown, cause: exception);
  }
}

Failure _fromStatusCode(int? statusCode, {required Object cause}) {
  switch (statusCode) {
    case 401:
      return Failure(FailureType.unauthorized, statusCode: 401, cause: cause);
    case 403:
      return Failure(FailureType.forbidden, statusCode: 403, cause: cause);
    case 404:
      return Failure(FailureType.notFound, statusCode: 404, cause: cause);
    case null:
      return Failure(FailureType.unknown, cause: cause);
    default:
      return Failure(FailureType.server, statusCode: statusCode, cause: cause);
  }
}

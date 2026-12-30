import 'package:equatable/equatable.dart';

/// 失败分类：数据层归一化后的、可面向用户的错误类型。
///
/// 只表达「哪一类错误」，不携带任何文案；文案由 UI 层按当前语言渲染，
/// 见 `lib/misc/failure_message.dart`。
enum FailureType {
  /// 无网络、域名无法解析、连接被拒绝等。
  network,

  /// 连接、发送或接收超时。
  timeout,

  /// 401：未登录或登录状态已失效。
  unauthorized,

  /// 403：没有访问权限。
  forbidden,

  /// 被 Cloudflare 拦截，需要用户在网页里完成安全验证。
  cloudflareChallenge,

  /// 404：内容不存在或已被删除。
  notFound,

  /// 5xx 及其它非预期的状态码。
  server,

  /// 页面解析失败（多为站点改版导致 HTML 结构变化）。
  parse,

  /// 无法归类。
  unknown,
}

/// 一次请求失败的描述。
///
/// 实现 [Exception] 以支持 `throw Failure(...)`；同时它也是 Bloc 错误状态
/// 里的字段类型，[type] 便于 `switch` 穷尽匹配。
class Failure extends Equatable implements Exception {
  const Failure(this.type, {this.statusCode, this.cause});

  final FailureType type;

  /// HTTP 状态码，仅在由响应状态判定时存在。
  final int? statusCode;

  /// 原始异常，只用于日志与排查，不参与相等性比较。
  final Object? cause;

  @override
  List<Object?> get props => [type, statusCode];

  @override
  String toString() {
    final code = statusCode;
    return code == null ? 'Failure($type)' : 'Failure($type, $code)';
  }
}

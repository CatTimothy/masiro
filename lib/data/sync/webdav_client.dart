import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:xml/xml.dart';

/// 面向用户的 WebDAV 失败分类。具体文案由界面层映射到本地化字符串。
enum WebDavFailureKind {
  invalidConfig,
  auth,
  forbidden,
  notFound,
  conflict,
  methodNotAllowed,
  insufficientStorage,
  timeout,
  network,
  protocol,
  server,
  canceled,
  unknown,
}

class WebDavException implements Exception {
  const WebDavException({
    required this.operation,
    required this.kind,
    required this.message,
    this.statusCode,
    this.cause,
  });

  final String operation;
  final WebDavFailureKind kind;
  final String message;
  final int? statusCode;
  final Object? cause;

  @override
  String toString() => 'WebDavException($operation, $kind, $statusCode): $message';
}

class WebDavFile {
  const WebDavFile({
    required this.name,
    this.size,
    this.lastModified,
  });

  final String name;
  final int? size;
  final DateTime? lastModified;
}

/// 标准 WebDAV + Basic Auth 的最小客户端。
///
/// 同步只需要根目录的文件列表、读、写、删，不递归、不创建子目录。
class WebDavClient {
  WebDavClient({
    required String url,
    required String username,
    required String password,
    Dio? dio,
    Duration timeout = const Duration(seconds: 120),
    Duration uploadTimeout = const Duration(minutes: 10),
    Duration downloadTimeout = const Duration(minutes: 10),
  })  : _root = _parseRoot(url),
        _dio = dio ?? Dio(),
        _uploadTimeout = uploadTimeout,
        _downloadTimeout = downloadTimeout {
    final options = _dio.options;
    options.validateStatus = (status) => true;
    options.followRedirects = false;
    options.connectTimeout = const Duration(seconds: 30);
    options.sendTimeout = timeout;
    options.receiveTimeout = timeout;
    if (username.isNotEmpty || password.isNotEmpty) {
      final token = base64Encode(utf8.encode('$username:$password'));
      _dio.options.headers['Authorization'] = 'Basic $token';
    }
  }

  final CancelToken _cancelToken = CancelToken();

  /// 中止本次任务里尚未完成的 WebDAV 请求。
  void cancel() {
    if (!_cancelToken.isCancelled) {
      _cancelToken.cancel('WebDAV task canceled');
    }
  }

  static const String _propfindBody = '''<?xml version="1.0" encoding="utf-8"?>
<d:propfind xmlns:d="DAV:">
  <d:prop>
    <d:resourcetype/>
    <d:getcontentlength/>
    <d:getlastmodified/>
  </d:prop>
</d:propfind>''';

  final Uri _root;
  final Dio _dio;
  final Duration _uploadTimeout;
  final Duration _downloadTimeout;

  Future<void> testConnection() async {
    await listFiles();
  }

  Future<List<WebDavFile>> listFiles() async {
    final response = await _send(
      'PROPFIND',
      _root,
      headers: const <String, dynamic>{
        'Depth': '1',
        'Content-Type': 'application/xml; charset=utf-8',
      },
      data: _propfindBody,
    );
    _ensureStatus(response, const <int>{200, 207});
    final body = response.data;
    if (body is! String) {
      throw const WebDavException(
        operation: 'list',
        kind: WebDavFailureKind.protocol,
        message: 'PROPFIND response is not XML text',
      );
    }
    try {
      return parseMultistatus(body);
    } on FormatException catch (error) {
      throw WebDavException(
        operation: 'list',
        kind: WebDavFailureKind.protocol,
        message: 'PROPFIND returned invalid XML',
        cause: error,
      );
    }
  }

  Future<Uint8List> download(String fileName) async {
    final response = await _send(
      'GET',
      _fileUri(fileName),
      responseType: ResponseType.bytes,
      receiveTimeout: _downloadTimeout,
    );
    _ensureStatus(response, const <int>{200});
    final data = response.data;
    if (data is Uint8List) {
      return data;
    }
    if (data is List<int>) {
      return Uint8List.fromList(data);
    }
    if (data is String) {
      return Uint8List.fromList(utf8.encode(data));
    }
    throw const WebDavException(
      operation: 'download',
      kind: WebDavFailureKind.protocol,
      message: 'GET response has no bytes',
    );
  }

  Future<void> upload(String fileName, List<int> bytes) async {
    final response = await _send(
      'PUT',
      _fileUri(fileName),
      headers: const <String, dynamic>{
        'Content-Type': 'application/octet-stream',
      },
      data: bytes,
      responseType: ResponseType.plain,
      sendTimeout: _uploadTimeout,
      receiveTimeout: _uploadTimeout,
    );
    _ensureStatus(response, const <int>{200, 201, 204});
  }

  /// WebDAV 服务端复制；服务端不支持、拒绝或目标冲突时返回 false，
  /// 让调用方回退到重新上传整份快照（部分服务端 COPY 覆盖已有文件会返回 409/423）。
  Future<bool> copy(String sourceFileName, String destinationFileName) async {
    final response = await _send(
      'COPY',
      _fileUri(sourceFileName),
      headers: <String, dynamic>{
        'Destination': _fileUri(destinationFileName).toString(),
        'Overwrite': 'T',
      },
      responseType: ResponseType.plain,
    );
    final status = response.statusCode;
    if (status == 200 || status == 201 || status == 204) {
      return true;
    }
    if (status == 403 || status == 405 || status == 409 ||
        status == 423 || status == 501) {
      return false;
    }
    _ensureStatus(response, const <int>{200, 201, 204});
    return true;
  }

  Future<void> delete(String fileName) async {
    final response = await _send(
      'DELETE',
      _fileUri(fileName),
      responseType: ResponseType.plain,
    );
    _ensureStatus(response, const <int>{200, 204, 404});
  }

  Uri get rootUri => _root;

  static Uri _parseRoot(String url) {
    final trimmed = url.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !uri.hasScheme ||
        uri.host.isEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw const WebDavException(
        operation: 'config',
        kind: WebDavFailureKind.invalidConfig,
        message: 'WebDAV URL must be an http(s) URL',
      );
    }
    final path = uri.path.endsWith('/') ? uri.path : '${uri.path}/';
    return uri.replace(path: path, query: null, fragment: null);
  }

  Uri _fileUri(String name) {
    final encoded = Uri.encodeComponent(name);
    return _root.replace(path: '${_root.path}$encoded');
  }

  Future<Response<dynamic>> _send(
    String method,
    Uri uri, {
    Object? data,
    Map<String, dynamic>? headers,
    ResponseType? responseType,
    Duration? sendTimeout,
    Duration? receiveTimeout,
  }) async {
    try {
      return await _dio.requestUri<dynamic>(
        uri,
        data: data,
        cancelToken: _cancelToken,
        options: Options(
          method: method,
          headers: headers,
          responseType: responseType ?? ResponseType.plain,
          sendTimeout: sendTimeout,
          receiveTimeout: receiveTimeout,
        ),
      );
    } on DioException catch (error) {
      final type = error.type;
      final WebDavFailureKind kind;
      if (type == DioExceptionType.connectionTimeout ||
          type == DioExceptionType.sendTimeout ||
          type == DioExceptionType.receiveTimeout) {
        kind = WebDavFailureKind.timeout;
      } else if (type == DioExceptionType.cancel) {
        kind = WebDavFailureKind.canceled;
      } else {
        kind = WebDavFailureKind.network;
      }
      throw WebDavException(
        operation: method.toLowerCase(),
        kind: kind,
        message: error.message ?? error.type.name,
        cause: error,
      );
    }
  }

  void _ensureStatus(Response<dynamic> response, Set<int> accepted) {
    final status = response.statusCode;
    if (status != null && accepted.contains(status)) {
      return;
    }
    final kind = switch (status) {
      401 => WebDavFailureKind.auth,
      403 => WebDavFailureKind.forbidden,
      404 => WebDavFailureKind.notFound,
      405 => WebDavFailureKind.methodNotAllowed,
      409 || 423 => WebDavFailureKind.conflict,
      507 => WebDavFailureKind.insufficientStorage,
      408 || 504 => WebDavFailureKind.timeout,
      final code when code != null && code >= 500 => WebDavFailureKind.server,
      _ => WebDavFailureKind.unknown,
    };
    throw WebDavException(
      operation: 'http',
      kind: kind,
      message: 'HTTP $status',
      statusCode: status,
    );
  }

  /// 解析 PROPFIND 的 multistatus。单独暴露以便单测。
  static List<WebDavFile> parseMultistatus(String xmlText) {
    final document = XmlDocument.parse(xmlText);
    final responses = document.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'response');
    final files = <String, WebDavFile>{};
    for (final response in responses) {
      final href = _directChildText(response, 'href');
      if (href == null) {
        continue;
      }
      final name = _fileNameFromHref(href);
      if (name == null) {
        continue;
      }
      final prop = _successfulProperties(response);
      if (prop == null) {
        continue;
      }
      final resourceType = prop.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'collection');
      if (resourceType.isNotEmpty) {
        continue;
      }
      final sizeText = _directChildText(prop, 'getcontentlength');
      final modifiedText = _directChildText(prop, 'getlastmodified');
      files[name] = WebDavFile(
        name: name,
        size: int.tryParse(sizeText ?? ''),
        lastModified: _parseHttpDate(modifiedText),
      );
    }
    final result = files.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return result;
  }

  static XmlElement? _successfulProperties(XmlElement response) {
    for (final propstat in response.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'propstat')) {
      final status = _directChildText(propstat, 'status') ?? '';
      if (!status.contains(' 200')) {
        continue;
      }
      for (final prop in propstat.childElements) {
        if (prop.name.local == 'prop') {
          return prop;
        }
      }
    }
    return null;
  }

  static String? _directChildText(XmlElement element, String localName) {
    for (final child in element.childElements) {
      if (child.name.local == localName) {
        return child.innerText.trim();
      }
    }
    return null;
  }

  static DateTime? _parseHttpDate(String? value) {
    if (value == null || value.isEmpty) {
      return null;
    }
    try {
      return HttpDate.parse(value).toUtc();
    } catch (_) {
      return null;
    }
  }

  static String? _fileNameFromHref(String href) {
    final trimmed = href.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final parsed = Uri.tryParse(trimmed);
    final path = parsed?.path ?? trimmed;
    if (path.endsWith('/')) {
      return null;
    }
    final segments = parsed?.pathSegments;
    final raw = segments != null && segments.isNotEmpty
        ? segments.last
        : path.split('/').last;
    if (raw.isEmpty) {
      return null;
    }
    try {
      return Uri.decodeComponent(raw);
    } catch (_) {
      return raw;
    }
  }
}

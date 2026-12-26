import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/sync/webdav_client.dart';

void main() {
  late HttpServer server;
  late Map<String, List<int>> files;
  late Duration putDelay;
  late bool copyUnsupported;
  late bool copyConflict;

  setUp(() async {
    files = <String, List<int>>{};
    putDelay = Duration.zero;
    copyUnsupported = false;
    copyConflict = false;
    final expectedAuth = 'Basic ${base64Encode(utf8.encode('user:pass'))}';
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final response = request.response;
      if (request.headers.value(HttpHeaders.authorizationHeader) != expectedAuth) {
        response.statusCode = HttpStatus.unauthorized;
        await response.close();
        return;
      }
      try {
        switch (request.method) {
          case 'PROPFIND':
            final items = files.entries.map((entry) {
              final name = Uri.encodeComponent(entry.key);
              return '<d:response><d:href>/dav/$name</d:href>'
                  '<d:propstat><d:prop><d:getcontentlength>'
                  '${entry.value.length}</d:getcontentlength></d:prop>'
                  '<d:status>HTTP/1.1 200 OK</d:status></d:propstat>'
                  '</d:response>';
            }).join();
            response.statusCode = 207;
            response.headers.contentType = ContentType('application', 'xml');
            response.write(
              '<d:multistatus xmlns:d="DAV:">$items</d:multistatus>',
            );
          case 'PUT':
            final chunks = <int>[];
            await for (final chunk in request) {
              chunks.addAll(chunk);
            }
            files[request.uri.pathSegments.last] = chunks;
            if (putDelay > Duration.zero) {
              await Future<void>.delayed(putDelay);
            }
            response.statusCode = 201;
          case 'COPY':
            if (copyUnsupported) {
              response.statusCode = 405;
            } else if (copyConflict) {
              response.statusCode = 409;
            } else {
              final destination = request.headers.value('destination');
              final destinationName = destination == null
                  ? null
                  : Uri.tryParse(destination)?.pathSegments.last;
              final source = files[request.uri.pathSegments.last];
              if (destinationName == null || source == null) {
                response.statusCode = 409;
              } else {
                files[destinationName] = List<int>.of(source);
                response.statusCode = 201;
              }
            }
          case 'GET':
            final content = files[request.uri.pathSegments.last];
            if (content == null) {
              response.statusCode = 404;
            } else {
              response.add(content);
            }
          case 'DELETE':
            files.remove(request.uri.pathSegments.last);
            response.statusCode = 204;
          default:
            response.statusCode = 405;
        }
      } catch (_) {
        response.statusCode = 500;
      } finally {
        try {
          await response.close();
        } catch (error) {
          // 客户端超时后连接可能已关闭；非预期错误仍然抛出。
          if (error is! StateError && error is! HttpException) {
            rethrow;
          }
        }
      }
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  test('真实 HTTP 请求：列举、上传、下载、删除', () async {
    final client = WebDavClient(
      url: 'http://127.0.0.1:${server.port}/dav/',
      username: 'user',
      password: 'pass',
    );
    final bytes = Uint8List.fromList(<int>[1, 2, 3, 4]);
    await client.upload('1-2.android.masiro', bytes);

    final listed = await client.listFiles();
    expect(listed.length, 1);
    expect(listed.first.name, '1-2.android.masiro');
    expect(listed.first.size, 4);

    final downloaded = await client.download('1-2.android.masiro');
    expect(downloaded, orderedEquals(<int>[1, 2, 3, 4]));

    await client.delete('1-2.android.masiro');
    expect(await client.listFiles(), isEmpty);
  });

  test('服务端 COPY 生成 latest，避免重复上传整份快照', () async {
    final client = WebDavClient(
      url: 'http://127.0.0.1:${server.port}/dav/',
      username: 'user',
      password: 'pass',
    );
    final bytes = Uint8List.fromList(<int>[5, 6, 7, 8]);
    await client.upload('1-2.android.masiro', bytes);

    expect(await client.copy('1-2.android.masiro', 'latest.masiro'), isTrue);
    final latest = await client.download('latest.masiro');
    expect(latest, orderedEquals(<int>[5, 6, 7, 8]));
  });

  test('服务端不支持 COPY 时返回 false 由调用方回退', () async {
    copyUnsupported = true;
    final client = WebDavClient(
      url: 'http://127.0.0.1:${server.port}/dav/',
      username: 'user',
      password: 'pass',
    );
    await client.upload('1-2.android.masiro', Uint8List(1));
    expect(await client.copy('1-2.android.masiro', 'latest.masiro'), isFalse);
  });

  test('COPY 覆盖已存在的 latest 返回 409 时也回退上传', () async {
    copyConflict = true;
    final client = WebDavClient(
      url: 'http://127.0.0.1:${server.port}/dav/',
      username: 'user',
      password: 'pass',
    );
    await client.upload('1-2.android.masiro', Uint8List(1));
    expect(await client.copy('1-2.android.masiro', 'latest.masiro'), isFalse);
  });

  test('取消进行中的上传会以 canceled 分类结束', () async {
    putDelay = const Duration(seconds: 2);
    final client = WebDavClient(
      url: 'http://127.0.0.1:${server.port}/dav/',
      username: 'user',
      password: 'pass',
    );
    final upload = client.upload(
      'cancel.masiro',
      Uint8List.fromList(<int>[1, 2, 3, 4]),
    );
    await Future<void>.delayed(const Duration(milliseconds: 100));
    client.cancel();
    await expectLater(
      upload,
      throwsA(
        isA<WebDavException>().having(
          (error) => error.kind,
          'kind',
          WebDavFailureKind.canceled,
        ),
      ),
    );
  });

  test('大文件上传使用独立的超时配置', () async {
    putDelay = const Duration(milliseconds: 300);
    final client = WebDavClient(
      url: 'http://127.0.0.1:${server.port}/dav/',
      username: 'user',
      password: 'pass',
      uploadTimeout: const Duration(milliseconds: 100),
    );
    await expectLater(
      client.upload('slow.masiro', Uint8List.fromList(<int>[1, 2, 3, 4])),
      throwsA(
        isA<WebDavException>().having(
          (error) => error.kind,
          'kind',
          WebDavFailureKind.timeout,
        ),
      ),
    );
  });
}

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/sync/webdav_client.dart';

void main() {
  late HttpServer server;
  late Map<String, List<int>> files;

  setUp(() async {
    files = <String, List<int>>{};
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
            response.statusCode = 201;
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
        await response.close();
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
}

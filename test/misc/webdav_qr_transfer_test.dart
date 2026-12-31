import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/misc/webdav_qr_transfer.dart';

void main() {
  test('WebDAV 配置二维码加解密往返', () {
    const payload = WebDavQrPayload(
      url: 'https://dav.example.com/remote.php/dav/files/u/',
      username: 'user',
      password: 'webdav-pass',
      syncPassword: 'sync-pass',
    );
    const pin = '123456';
    final uri = encodeWebDavQr(payload, pin);
    expect(uri.startsWith('masiro://webdav?v=1&d='), isTrue);
    expect(isWebDavQrUri(uri), isTrue);
    expect(uri.contains('webdav-pass'), isFalse);

    final decoded = decodeWebDavQr(uri, pin);
    expect(decoded.url, payload.url);
    expect(decoded.username, payload.username);
    expect(decoded.password, payload.password);
    expect(decoded.syncPassword, payload.syncPassword);

    expect(
      () => decodeWebDavQr(uri, '000000'),
      throwsA(
        isA<WebDavQrException>().having(
          (error) => error.kind,
          'kind',
          WebDavQrError.wrongPinOrTampered,
        ),
      ),
    );
  });

  test('非本应用二维码被拒绝', () {
    expect(isWebDavQrUri('https://example.com'), isFalse);
    expect(
      () => decodeWebDavQr('https://example.com', '123456'),
      throwsA(
        isA<WebDavQrException>().having(
          (error) => error.kind,
          'kind',
          WebDavQrError.notWebDavQr,
        ),
      ),
    );
  });

  test('后台生成和读取，密码错误照常报错', () async {
    const payload = WebDavQrPayload(
      url: 'https://dav.example.com/remote.php/dav/files/u/',
      username: 'user',
      password: 'webdav-pass',
      syncPassword: 'sync-pass',
    );
    final uri = await encodeWebDavQrInBackground(payload, '123456');
    final decoded = await decodeWebDavQrInBackground(uri, '123456');
    expect(decoded.toJson(), payload.toJson());
    await expectLater(
      decodeWebDavQrInBackground(uri, '000000'),
      throwsA(isA<WebDavQrException>()),
    );
  });
}

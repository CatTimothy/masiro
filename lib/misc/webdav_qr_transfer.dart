import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/api.dart'
    show InvalidCipherTextException, KeyParameter, AEADParameters;
import 'package:pointycastle/block/aes.dart';
import 'package:pointycastle/block/modes/gcm.dart';
import 'package:pointycastle/digests/sha256.dart';
import 'package:pointycastle/key_derivators/api.dart' show Pbkdf2Parameters;
import 'package:pointycastle/key_derivators/pbkdf2.dart';
import 'package:pointycastle/macs/hmac.dart';

/// 本机 WebDAV 配置二维码的明文内容。
class WebDavQrPayload {
  const WebDavQrPayload({
    required this.url,
    required this.username,
    required this.password,
    required this.syncPassword,
  });

  final String url;
  final String username;
  final String password;
  final String syncPassword;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'url': url,
        'user': username,
        'pass': password,
        'syncPass': syncPassword,
      };

  factory WebDavQrPayload.fromJson(Map<String, dynamic> json) {
    return WebDavQrPayload(
      url: json['url']?.toString() ?? '',
      username: json['user']?.toString() ?? '',
      password: json['pass']?.toString() ?? '',
      syncPassword: json['syncPass']?.toString() ?? '',
    );
  }
}

enum WebDavQrError {
  notWebDavQr,
  unsupportedVersion,
  malformed,
  wrongPinOrTampered,
}

class WebDavQrException implements Exception {
  const WebDavQrException(this.kind, [this.message = '']);

  final WebDavQrError kind;
  final String message;

  @override
  String toString() => 'WebDavQrException($kind): $message';
}

const _scheme = 'masiro';
const _host = 'webdav';
const _version = 1;
const _pbkdf2Iterations = 200000;
const _keyLengthBytes = 32;
const _saltLengthBytes = 16;
const _ivLengthBytes = 12;
const _gcmTagBits = 128;
const _minBlobLength = _saltLengthBytes + _ivLengthBytes + 16;

String generateWebDavPin() {
  final random = Random.secure();
  final buffer = StringBuffer();
  for (var i = 0; i < 6; i++) {
    buffer.write(random.nextInt(10));
  }
  return buffer.toString();
}

bool isWebDavQrUri(String raw) {
  final uri = Uri.tryParse(raw.trim());
  return uri != null &&
      uri.scheme == _scheme &&
      uri.host == _host &&
      (uri.queryParameters['d']?.isNotEmpty ?? false);
}

/// 密钥推导要算二十万轮，放到后台 isolate，界面不会卡住。
Future<String> encodeWebDavQrInBackground(
  WebDavQrPayload payload,
  String pin,
) =>
    Isolate.run(() => encodeWebDavQr(payload, pin));

/// 同 [encodeWebDavQrInBackground]；解密失败照常抛出 [WebDavQrException]。
Future<WebDavQrPayload> decodeWebDavQrInBackground(String raw, String pin) =>
    Isolate.run(() => decodeWebDavQr(raw, pin));

String encodeWebDavQr(WebDavQrPayload payload, String pin) {
  final plaintext = utf8.encode(jsonEncode(payload.toJson()));
  final salt = _randomBytes(_saltLengthBytes);
  final iv = _randomBytes(_ivLengthBytes);
  final key = _deriveKey(pin, salt);
  final ciphertext = _gcm(true, key, iv, Uint8List.fromList(plaintext));
  final blob = Uint8List(salt.length + iv.length + ciphertext.length);
  blob.setAll(0, salt);
  blob.setAll(salt.length, iv);
  blob.setAll(salt.length + iv.length, ciphertext);
  final data = base64Url.encode(blob).replaceAll('=', '');
  return '$_scheme://$_host?v=$_version&d=$data';
}

WebDavQrPayload decodeWebDavQr(String raw, String pin) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || uri.scheme != _scheme || uri.host != _host) {
    throw const WebDavQrException(WebDavQrError.notWebDavQr);
  }
  final version = int.tryParse(uri.queryParameters['v'] ?? '');
  if (version == null) {
    throw const WebDavQrException(WebDavQrError.malformed);
  }
  if (version > _version) {
    throw const WebDavQrException(WebDavQrError.unsupportedVersion);
  }
  final data = uri.queryParameters['d'];
  if (data == null || data.isEmpty) {
    throw const WebDavQrException(WebDavQrError.malformed);
  }
  Uint8List blob;
  try {
    blob = base64Url.decode(_repad(data));
  } catch (_) {
    throw const WebDavQrException(WebDavQrError.malformed);
  }
  if (blob.length < _minBlobLength) {
    throw const WebDavQrException(WebDavQrError.malformed);
  }
  final salt = Uint8List.sublistView(blob, 0, _saltLengthBytes);
  final iv = Uint8List.sublistView(
    blob,
    _saltLengthBytes,
    _saltLengthBytes + _ivLengthBytes,
  );
  final ciphertext = Uint8List.sublistView(
    blob,
    _saltLengthBytes + _ivLengthBytes,
  );
  final key = _deriveKey(pin, salt);
  Uint8List plaintext;
  try {
    plaintext = _gcm(false, key, iv, ciphertext);
  } on InvalidCipherTextException {
    throw const WebDavQrException(WebDavQrError.wrongPinOrTampered);
  } catch (_) {
    throw const WebDavQrException(WebDavQrError.wrongPinOrTampered);
  }
  try {
    final json = jsonDecode(utf8.decode(plaintext));
    if (json is! Map) {
      throw const WebDavQrException(WebDavQrError.malformed);
    }
    return WebDavQrPayload.fromJson(Map<String, dynamic>.from(json));
  } on WebDavQrException {
    rethrow;
  } catch (_) {
    throw const WebDavQrException(WebDavQrError.malformed);
  }
}

Uint8List _randomBytes(int length) {
  final random = Random.secure();
  final bytes = Uint8List(length);
  for (var i = 0; i < length; i++) {
    bytes[i] = random.nextInt(256);
  }
  return bytes;
}

Uint8List _deriveKey(String pin, Uint8List salt) {
  final derivator = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
    ..init(Pbkdf2Parameters(salt, _pbkdf2Iterations, _keyLengthBytes));
  return derivator.process(Uint8List.fromList(utf8.encode(pin)));
}

Uint8List _gcm(
  bool encrypt,
  Uint8List key,
  Uint8List iv,
  Uint8List input,
) {
  final cipher = GCMBlockCipher(AESEngine())
    ..init(
      encrypt,
      AEADParameters(KeyParameter(key), _gcmTagBits, iv, Uint8List(0)),
    );
  return cipher.process(input);
}

String _repad(String value) {
  final remainder = value.length % 4;
  if (remainder == 0) {
    return value;
  }
  return value.padRight(value.length + (4 - remainder), '=');
}

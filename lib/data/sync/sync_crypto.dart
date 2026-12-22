import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;

/// WebDAV 快照的加密实现。
///
/// 与手动备份保持同一套思路（PBKDF2-SHA256 派生 + AES-256-CBC），但使用
/// 独立标记，避免和手动备份的 `MASIRO1` 串用。
class SyncCrypto {
  const SyncCrypto._();

  static const String _magic = 'MASIROSYNC1';
  static const String _binaryMagic = 'MASIROSYNCB1';
  static const int _iterations = 20000;

  static String encrypt(String plain, String password) {
    if (password.isEmpty) {
      throw ArgumentError.value(password, 'password', '同步密码不能为空');
    }
    final random = Random.secure();
    final salt = Uint8List.fromList(
      List<int>.generate(16, (_) => random.nextInt(256)),
    );
    final iv = Uint8List.fromList(
      List<int>.generate(16, (_) => random.nextInt(256)),
    );
    final keyBytes = _deriveKey(password, salt);
    final encrypter = enc.Encrypter(
      enc.AES(
        enc.Key(Uint8List.fromList(keyBytes)),
        mode: enc.AESMode.cbc,
      ),
    );
    final encrypted = encrypter.encrypt(plain, iv: enc.IV(iv));
    return [
      _magic,
      base64Url.encode(salt),
      base64Url.encode(iv),
      base64Url.encode(encrypted.bytes),
    ].join('.');
  }

  /// 大字体/纸张资源是二进制，不能放进 JSON 的 base64 字符串里反复膨胀。
  /// 用同一套 PBKDF2 + AES-256-CBC 加密成字节流，供单文件快照使用。
  static Uint8List encryptBytes(Uint8List plain, String password) {
    if (password.isEmpty) {
      throw ArgumentError.value(password, 'password', '同步密码不能为空');
    }
    final random = Random.secure();
    final salt = Uint8List.fromList(
      List<int>.generate(16, (_) => random.nextInt(256)),
    );
    final iv = Uint8List.fromList(
      List<int>.generate(16, (_) => random.nextInt(256)),
    );
    final keyBytes = _deriveKey(password, salt);
    final encrypter = enc.Encrypter(
      enc.AES(
        enc.Key(Uint8List.fromList(keyBytes)),
        mode: enc.AESMode.cbc,
      ),
    );
    final encrypted = encrypter.encryptBytes(plain, iv: enc.IV(iv));
    final builder = BytesBuilder(copy: false)
      ..add(utf8.encode(_binaryMagic))
      ..add(salt)
      ..add(iv)
      ..add(encrypted.bytes);
    return builder.toBytes();
  }

  static bool looksEncryptedBytes(List<int> payload) {
    final magic = utf8.encode(_binaryMagic);
    if (payload.length < magic.length) {
      return false;
    }
    for (var i = 0; i < magic.length; i++) {
      if (payload[i] != magic[i]) {
        return false;
      }
    }
    return true;
  }

  static Uint8List? decryptBytes(Uint8List payload, String password) {
    try {
      final magic = utf8.encode(_binaryMagic);
      if (payload.length < magic.length + 32) {
        return null;
      }
      for (var i = 0; i < magic.length; i++) {
        if (payload[i] != magic[i]) {
          return null;
        }
      }
      final salt = Uint8List.fromList(
        payload.sublist(magic.length, magic.length + 16),
      );
      final iv = Uint8List.fromList(
        payload.sublist(magic.length + 16, magic.length + 32),
      );
      final data = Uint8List.fromList(payload.sublist(magic.length + 32));
      final keyBytes = _deriveKey(password, salt);
      final encrypter = enc.Encrypter(
        enc.AES(
          enc.Key(Uint8List.fromList(keyBytes)),
          mode: enc.AESMode.cbc,
        ),
      );
      final decrypted = encrypter.decryptBytes(
        enc.Encrypted(data),
        iv: enc.IV(iv),
      );
      return Uint8List.fromList(decrypted);
    } catch (_) {
      return null;
    }
  }

  /// 解密失败返回 null：调用方需要把“密码错误/数据损坏”统一展示。
  static String? decrypt(String payload, String password) {
    try {
      final parts = payload.trim().split('.');
      if (parts.length != 4 || parts.first != _magic) {
        return null;
      }
      final salt = base64Url.decode(parts[1]);
      final iv = base64Url.decode(parts[2]);
      final data = base64Url.decode(parts[3]);
      final keyBytes = _deriveKey(password, salt);
      final encrypter = enc.Encrypter(
        enc.AES(
          enc.Key(Uint8List.fromList(keyBytes)),
          mode: enc.AESMode.cbc,
        ),
      );
      return encrypter.decrypt(
        enc.Encrypted(Uint8List.fromList(data)),
        iv: enc.IV(Uint8List.fromList(iv)),
      );
    } catch (_) {
      return null;
    }
  }

  static bool looksEncrypted(String payload) =>
      payload.trim().startsWith('$_magic.');

  /// 与现有手动备份一致的简化 PBKDF2-SHA256（单块 32 字节）。
  static List<int> _deriveKey(String password, Uint8List salt) {
    final base = <int>[...utf8.encode(password), ...salt];
    var block = sha256.convert(base).bytes;
    for (var i = 0; i < _iterations; i++) {
      block = sha256.convert(block).bytes;
    }
    return block;
  }
}

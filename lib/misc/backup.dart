import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter/material.dart';
import 'package:masiro/data/database/dao/app_configuration_dao.dart';
import 'package:masiro/data/database/dao/chapter_record_dao.dart';
import 'package:masiro/data/database/dao/user_dao.dart';
import 'package:masiro/data/database/entity/chapter_record_entity.dart';
import 'package:masiro/data/database/entity/current_cookie_entity.dart';
import 'package:masiro/data/database/entity/user_entity.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/sync/sync_types.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/backup_file.dart';
import 'package:masiro/misc/reader_font.dart';
import 'package:masiro/misc/reader_paper.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 备份导出 / 导入。
///
/// 内容：所有登录账号（含 cookie）、当前账号、SharedPreferences（设置、历史等）；
/// 消息中心内容缓存和未读红点缓存是设备本地缓存，不进入备份。
/// 用口令加密：PBKDF2-SHA256 派生密钥 + AES-256-CBC。
/// 导出串形如 `MASIRO1.<salt>.<iv>.<cipher>`（后三段 base64）。
class BackupService {
  BackupService._();

  static const _magic = 'MASIRO1';
  static const _iterations = 20000;

  /// 导出全部数据（口令加密后的字符串）。
  static Future<String> export({required String password}) async {
    final userDao = getIt<UserDao>();
    final users = await userDao.getUserList();
    final current = await userDao.getCurrentCookie();
    final prefs = await SharedPreferences.getInstance();
    final config = await getIt<AppConfigurationDao>().getAppConfiguration();

    final map = <String, dynamic>{
      'app': 'masiro',
      'v': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      'users': [
        for (final user in users)
          {
            'id': user.userId,
            'name': user.userName,
            'lastSignInTime': user.lastSignInTime,
            'cookies': [
              for (final pair in user.cookieList)
                {'k': pair.key, 'v': pair.value},
            ],
          },
      ],
      'current': current == null
          ? null
          : {
              'userId': current.userId,
              'cookies': [
                for (final pair in current.cookieList)
                  {'k': pair.key, 'v': pair.value},
              ],
            },
      'prefs': {
        for (final key in prefs.getKeys())
          if (!isLocalBackupExcludedPreferenceKey(key))
            key: _encodePref(prefs.get(key)),
      },
      // 阅读进度：每章一条，positionJson 里是精确到「元素+字」的位置
      'records': [
        for (final record in (await getIt<ChapterRecordDao>()
            .getAllChapterRecords()))
          {
            'chapterId': record.chapterId,
            'novelId': record.novelId,
            'mode': record.readingMode.name,
            'position': record.positionJson,
            'userId': record.userId,
          },
      ],
      'config': config == null
          ? null
          : {
              'themeMode': config.themeMode.name,
              'themeColor': config.themeColor,
              'fontSize': config.fontSize,
            },
    };
    final plain = jsonEncode(map);
    final encrypted = _encrypt(plain, password);
    return '$_magic.$encrypted';
  }

  /// 只导出当前账号（用于分享账号）。
  static Future<String?> exportCurrentAccount({
    required String password,
  }) async {
    final userDao = getIt<UserDao>();
    final current = await userDao.getCurrentCookie();
    if (current == null) {
      return null;
    }
    final user = await userDao.getUser(current.userId);
    if (user == null) {
      return null;
    }
    final map = <String, dynamic>{
      'app': 'masiro',
      'v': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'users': [
        {
          'id': user.userId,
          'name': user.userName,
          'lastSignInTime': user.lastSignInTime,
          'cookies': [
            for (final pair in user.cookieList)
              {'k': pair.key, 'v': pair.value},
          ],
        },
      ],
      'current': {
        'userId': current.userId,
        'cookies': [
          for (final pair in current.cookieList)
            {'k': pair.key, 'v': pair.value},
        ],
      },
      'prefs': <String, dynamic>{},
    };
    return '$_magic.${_encrypt(jsonEncode(map), password)}';
  }

  /// 导入备份；返回恢复的账号数。
  static Future<({bool ok, int users, String? error})> import({
    required String content,
    required String password,
  }) async {
    try {
      final parts = content.trim().split('.');
      if (parts.length != 4 || parts.first != _magic) {
        return (ok: false, users: 0, error: '备份格式不正确');
      }
      final plain = _decrypt(parts.sublist(1).join('.'), password);
      if (plain == null) {
        return (ok: false, users: 0, error: '口令错误或数据损坏');
      }
      final map = jsonDecode(plain) as Map<String, dynamic>;
      final userDao = getIt<UserDao>();
      var count = 0;

      final users = map['users'];
      if (users is List) {
        for (final item in users) {
          if (item is! Map) {
            continue;
          }
          final entity = _userFromJson(item);
          if (entity == null) {
            continue;
          }
          await userDao.putUser(entity);
          count++;
        }
      }

      final current = map['current'];
      if (current is Map) {
        final userId = _asInt(current['userId']);
        final cookies = _cookiesFromJson(current['cookies']);
        if (userId != null) {
          await userDao.putCurrentCookie(
            CurrentCookieEntity(
              userId: userId,
              cookieList: cookies,
            ),
          );
        }
      }

      final config = map['config'];
      if (config is Map) {
        final dao = getIt<AppConfigurationDao>();
        final old = await dao.getAppConfiguration();
        if (old != null) {
          await dao.putAppConfiguration(
            old.copyWith(
              themeMode: ThemeMode.values.firstWhere(
                (mode) => mode.name == '${config['themeMode']}',
                orElse: () => old.themeMode,
              ),
              themeColor: _asInt(config['themeColor']) ?? old.themeColor,
              fontSize: _asInt(config['fontSize']) ?? old.fontSize,
            ),
          );
        }
      }

      // 阅读进度（v2 起才有；旧备份没有这段，跳过即可）
      final records = map['records'];
      if (records is List) {
        final recordDao = getIt<ChapterRecordDao>();
        final restored = <ChapterRecordEntity>[];
        for (final item in records) {
          if (item is! Map) {
            continue;
          }
          final chapterId = _asInt(item['chapterId']);
          final novelId = _asInt(item['novelId']);
          final userId = _asInt(item['userId']);
          if (chapterId == null || novelId == null || userId == null) {
            continue;
          }
          restored.add(
            ChapterRecordEntity(
              chapterId: chapterId,
              novelId: novelId,
              progress: 0,
              readingMode: ChapterReadingMode.values.firstWhere(
                (mode) => mode.name == '${item['mode']}',
                orElse: () => ChapterReadingMode.page,
              ),
              positionJson: item['position'] as String?,
              userId: userId,
            ),
          );
        }
        if (restored.isNotEmpty) {
          await recordDao.putAllChapterRecords(restored);
        }
      }

      final prefs = map['prefs'];
      if (prefs is Map) {
        final prefsInstance = await SharedPreferences.getInstance();
        for (final entry in prefs.entries) {
          final value = entry.value;
          if (value is! Map || isLocalBackupExcludedPreferenceKey('${entry.key}')) {
            continue;
          }
          await _restorePref(prefsInstance, '${entry.key}', value);
        }
      }
      // 压缩包里还原出来的背景图路径要覆盖 prefs 里的旧绝对路径，
      // 否则导入后背景图指向另一台设备上的文件，显示不出来。
      final restoredPaper = BackupFile.restoredPaperImage;
      if (restoredPaper != null) {
        await PreferencesRepository().setReaderPaperImage(restoredPaper);
        BackupFile.restoredPaperImage = null;
        // 备份里的「图片是否深色」可能缺失或来自旧设备；用实际还原的
        // 图片重新算一次，否则自动反色会按浅色图处理，直到重启才修正。
        final stats = await paperImageStats(restoredPaper);
        await ReaderPaper.load()
            .copyWith(
              imageIsDark: stats.luminance < 0.45,
              imageColor: stats.color,
            )
            .save();
      }
      // 字体文件同理：覆盖被导入的旧绝对路径
      final restoredReaderFont = BackupFile.restoredReaderFont;
      if (restoredReaderFont != null) {
        await PreferencesRepository().setReaderFontFilePath(restoredReaderFont);
        BackupFile.restoredReaderFont = null;
      }
      final restoredUiFont = BackupFile.restoredUiFont;
      if (restoredUiFont != null) {
        await PreferencesRepository().setUiFontFilePath(restoredUiFont);
        BackupFile.restoredUiFont = null;
      }
      // 恢复字体选择并注册到引擎
      final prefsAfter = PreferencesRepository();
      readerFontFamilyNotifier.value = prefsAfter.readerFontFamily;
      uiFontFamilyNotifier.value = prefsAfter.uiFontFamily;
      await loadCustomReaderFont(prefsAfter);
      await loadCustomUiFont(prefsAfter);
      return (ok: true, users: count, error: null);
    } catch (error) {
      return (ok: false, users: 0, error: '$error');
    }
  }

  static UserEntity? _userFromJson(Map json) {
    final id = _asInt(json['id']);
    if (id == null) {
      return null;
    }
    return UserEntity(
      userId: id,
      userName: '${json['name'] ?? ''}',
      lastSignInTime: _asInt(json['lastSignInTime']) ?? 0,
      cookieList: _cookiesFromJson(json['cookies']),
    );
  }

  static List<KeyValuePair> _cookiesFromJson(dynamic value) {
    final list = <KeyValuePair>[];
    if (value is! List) {
      return list;
    }
    for (final item in value) {
      if (item is Map) {
        list.add(keyValuePair('${item['k']}', '${item['v']}'));
      }
    }
    return list;
  }

  static int? _asInt(dynamic value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    return int.tryParse('$value');
  }

  static Map<String, dynamic> _encodePref(Object? value) {
    if (value is bool) {
      return {'t': 'b', 'v': value};
    }
    if (value is int) {
      return {'t': 'i', 'v': value};
    }
    if (value is double) {
      return {'t': 'd', 'v': value};
    }
    if (value is List) {
      return {
        't': 'l',
        'v': [for (final item in value) '$item'],
      };
    }
    return {'t': 's', 'v': '$value'};
  }

  static Future<void> _restorePref(
    SharedPreferences prefs,
    String key,
    Map value,
  ) async {
    final type = '${value['t'] ?? 's'}';
    final raw = value['v'];
    switch (type) {
      case 'b':
        if (raw is bool) {
          await prefs.setBool(key, raw);
        }
      case 'i':
        final number = _asInt(raw);
        if (number != null) {
          await prefs.setInt(key, number);
        }
      case 'd':
        if (raw is num) {
          await prefs.setDouble(key, raw.toDouble());
        }
      case 'l':
        if (raw is List) {
          await prefs.setStringList(key, [for (final item in raw) '$item']);
        }
      default:
        await prefs.setString(key, '$raw');
    }
  }

  static String _encrypt(String plain, String password) {
    final random = Random.secure();
    final salt = Uint8List.fromList(
      List<int>.generate(16, (_) => random.nextInt(256)),
    );
    final iv = Uint8List.fromList(
      List<int>.generate(16, (_) => random.nextInt(256)),
    );
    final keyBytes = _deriveKey(password, salt);
    final encrypter = enc.Encrypter(
      enc.AES(enc.Key(Uint8List.fromList(keyBytes)), mode: enc.AESMode.cbc),
    );
    final encrypted = encrypter.encrypt(plain, iv: enc.IV(iv));
    return [
      base64Url.encode(salt),
      base64Url.encode(iv),
      base64Url.encode(encrypted.bytes),
    ].join('.');
  }

  static String? _decrypt(String payload, String password) {
    try {
      final parts = payload.split('.');
      if (parts.length != 3) {
        return null;
      }
      final salt = base64Url.decode(parts[0]);
      final iv = base64Url.decode(parts[1]);
      final data = base64Url.decode(parts[2]);
      final keyBytes = _deriveKey(password, salt);
      final encrypter = enc.Encrypter(
        enc.AES(enc.Key(Uint8List.fromList(keyBytes)), mode: enc.AESMode.cbc),
      );
      return encrypter.decrypt(
        enc.Encrypted(Uint8List.fromList(data)),
        iv: enc.IV(Uint8List.fromList(iv)),
      );
    } catch (_) {
      return null;
    }
  }

  /// PBKDF2-SHA256（简化实现，单块 32 字节）。
  static List<int> _deriveKey(String password, Uint8List salt) {
    final base = <int>[...utf8.encode(password), ...salt];
    var block = sha256.convert(base).bytes;
    for (var i = 0; i < _iterations; i++) {
      block = sha256.convert(block).bytes;
    }
    return block;
  }
}

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/database/dao/app_configuration_dao.dart';
import 'package:masiro/data/database/dao/chapter_record_dao.dart';
import 'package:masiro/data/database/dao/user_dao.dart';
import 'package:masiro/data/database/entity/chapter_record_entity.dart';
import 'package:masiro/data/database/entity/current_cookie_entity.dart';
import 'package:masiro/data/database/entity/user_entity.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/data/repository/novel_blacklist_store.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/profile_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/data/sync/login_cookie_restore.dart';
import 'package:masiro/data/sync/login_session_validator.dart';
import 'package:masiro/data/sync/sync_config.dart';
import 'package:masiro/data/sync/sync_crypto.dart';
import 'package:masiro/data/sync/sync_types.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/app_version.dart';
import 'package:masiro/misc/cookie.dart';
import 'package:masiro/misc/reader_font.dart';
import 'package:masiro/misc/reader_paper.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SyncSnapshotFormatException implements Exception {
  const SyncSnapshotFormatException(this.message);

  final String message;

  @override
  String toString() => 'SyncSnapshotFormatException: $message';
}

/// 同步快照的加密编解码。
class SyncSnapshotCodec {
  const SyncSnapshotCodec._();

  static const String formatName = 'masiro-sync';
  static const int schemaVersion = 1;

  static String encode(Map<String, dynamic> snapshot, String password) {
    return SyncCrypto.encrypt(jsonEncode(snapshot), password);
  }

  static Map<String, dynamic> decode(String payload, String password) {
    final plain = SyncCrypto.decrypt(payload, password);
    if (plain == null) {
      throw const SyncSnapshotFormatException('同步密码错误或快照损坏');
    }
    try {
      return _validate(jsonDecode(plain));
    } on SyncSnapshotFormatException {
      rethrow;
    } catch (error) {
      throw SyncSnapshotFormatException('快照内容无法解析: $error');
    }
  }

  /// 单文件二进制快照：元数据 JSON + 所有字体/纸张的原始（已按文件 gzip）
  /// 字节放在同一个加密文件里，不再产生 asset_*.partNNNN 附属文件。
  static Uint8List encodeBinary(
    Map<String, dynamic> snapshot,
    String password,
  ) {
    final meta = Map<String, dynamic>.from(snapshot);
    final assets = <List<int>>[];
    final files = meta['files'];
    if (files is List) {
      final nextFiles = <Map<String, dynamic>>[];
      for (final raw in files) {
        if (raw is! Map) {
          continue;
        }
        final item = Map<String, dynamic>.from(raw);
        final field = item['bytes'] is String
            ? 'bytes'
            : item['bytesGzip'] is String
                ? 'bytesGzip'
                : null;
        if (field != null) {
          final bytes = base64Decode(item[field] as String);
          item.remove('bytes');
          item.remove('bytesGzip');
          item['assetGzip'] = field == 'bytesGzip';
          item['assetBytes'] = bytes.length;
          assets.add(bytes);
        }
        nextFiles.add(item);
      }
      meta['files'] = nextFiles;
    }
    return _assembleBinary(meta, assets, password);
  }

  /// 备份上传路径：快照只携带文件路径，真正的文件读取、gzip、组装和加密
  /// 都在调用方的工作 isolate 中完成，避免大数据阻塞 UI isolate。
  static Uint8List encodeBinaryFromLocalFiles(
    Map<String, dynamic> snapshot,
    String password,
  ) {
    final meta = Map<String, dynamic>.from(snapshot);
    final assets = <List<int>>[];
    final files = meta['files'];
    if (files is List) {
      final nextFiles = <Map<String, dynamic>>[];
      for (final raw in files) {
        if (raw is! Map) {
          continue;
        }
        final item = Map<String, dynamic>.from(raw);
        final localPath = item.remove('localPath');
        if (localPath is String && localPath.isNotEmpty) {
          final bytes = File(localPath).readAsBytesSync();
          final gzipped = bytes.length >= _gzipFileThreshold
              ? gzip.encode(bytes)
              : null;
          final useGzip = gzipped != null && gzipped.length < bytes.length;
          final stored = useGzip ? gzipped : bytes;
          item['assetGzip'] = useGzip;
          // 必须是实际写入资源区的字节数（gzip 时为压缩后的长度），
          // 否则解码端会按原始文件大小越界读取，报“快照资源数据损坏”。
          item['assetBytes'] = stored.length;
          assets.add(stored);
        }
        nextFiles.add(item);
      }
      meta['files'] = nextFiles;
    }
    return _assembleBinary(meta, assets, password);
  }

  static const int _gzipFileThreshold = 128 * 1024;

  static Uint8List _assembleBinary(
    Map<String, dynamic> meta,
    List<List<int>> assets,
    String password,
  ) {
    final metaBytes = utf8.encode(jsonEncode(meta));
    final builder = BytesBuilder(copy: false);
    final header = ByteData(4)..setUint32(0, metaBytes.length, Endian.big);
    builder
      ..add(header.buffer.asUint8List())
      ..add(metaBytes);
    for (final asset in assets) {
      builder.add(asset);
    }
    return SyncCrypto.encryptBytes(builder.takeBytes(), password);
  }

  static Map<String, dynamic> decodeBytes(
    Uint8List payload,
    String password,
  ) {
    if (!SyncCrypto.looksEncryptedBytes(payload)) {
      try {
        return decode(utf8.decode(payload), password);
      } catch (error) {
        if (error is SyncSnapshotFormatException) {
          rethrow;
        }
        throw SyncSnapshotFormatException('快照内容无法解析: $error');
      }
    }
    final plain = SyncCrypto.decryptBytes(payload, password);
    if (plain == null) {
      throw const SyncSnapshotFormatException('同步密码错误或快照损坏');
    }
    try {
      if (plain.length < 4) {
        throw const SyncSnapshotFormatException('快照内容不完整');
      }
      final metaLength =
          ByteData.sublistView(plain, 0, 4).getUint32(0, Endian.big);
      if (metaLength <= 0 || 4 + metaLength > plain.length) {
        throw const SyncSnapshotFormatException('快照元数据损坏');
      }
      final map = _validate(
        jsonDecode(utf8.decode(plain.sublist(4, 4 + metaLength))),
      );
      var offset = 4 + metaLength;
      final files = map['files'];
      if (files is List) {
        for (final raw in files) {
          if (raw is! Map) {
            continue;
          }
          final length = (raw['assetBytes'] as num?)?.toInt();
          if (length == null) {
            continue;
          }
          if (length < 0 || offset + length > plain.length) {
            throw const SyncSnapshotFormatException('快照资源数据损坏');
          }
          final data = plain.sublist(offset, offset + length);
          offset += length;
          raw[raw['assetGzip'] == true ? 'bytesGzip' : 'bytes'] =
              base64Encode(data);
        }
      }
      if (offset != plain.length) {
        throw const SyncSnapshotFormatException('快照内容长度不一致');
      }
      return map;
    } on SyncSnapshotFormatException {
      rethrow;
    } catch (error) {
      throw SyncSnapshotFormatException('快照内容无法解析: $error');
    }
  }

  static Map<String, dynamic> _validate(dynamic decoded) {
    if (decoded is! Map) {
      throw const SyncSnapshotFormatException('快照根节点不是对象');
    }
    final map = Map<String, dynamic>.from(decoded);
    if (map['format'] != formatName) {
      throw const SyncSnapshotFormatException('不是 Masiro 同步快照');
    }
    final schemaValue = map['schema'];
    final schema =
        schemaValue is int ? schemaValue : int.tryParse('$schemaValue');
    if (schema == null || schema < 1 || schema > schemaVersion) {
      throw const SyncSnapshotFormatException('不支持的快照版本');
    }
    return map;
  }
}

/// 从本地数据生成同步快照，或把远端快照应用到本地。
///
/// 这里只处理数据；版本比较、上传/下载、触发时机由 SyncService 负责。
class SyncSnapshotService {
  SyncSnapshotService({
    UserDao? userDao,
    ChapterRecordDao? chapterRecordDao,
    AppConfigurationDao? appConfigurationDao,
    LoginSessionValidator? loginSessionValidator,
  })  : _userDao = userDao,
        _chapterRecordDao = chapterRecordDao,
        _appConfigurationDao = appConfigurationDao,
        _loginSessionValidator =
            loginSessionValidator ?? LoginSessionValidator();

  static const List<String> _filePathPreferenceKeys = <String>[
    'reader_font_file',
    'ui_font_file',
    'reader_paper_image',
  ];

  final UserDao? _userDao;
  final ChapterRecordDao? _chapterRecordDao;
  final AppConfigurationDao? _appConfigurationDao;
  final LoginSessionValidator _loginSessionValidator;

  UserDao get userDao => _userDao ?? getIt<UserDao>();

  ChapterRecordDao get chapterRecordDao =>
      _chapterRecordDao ?? getIt<ChapterRecordDao>();

  AppConfigurationDao get appConfigurationDao =>
      _appConfigurationDao ?? getIt<AppConfigurationDao>();

  Future<Map<String, dynamic>> build({
    required SyncConfig config,
    required int version,
    required String deviceId,
    required SyncPlatform platform,
    bool includeFileContents = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final snapshot = <String, dynamic>{
      'app': 'masiro',
      'format': SyncSnapshotCodec.formatName,
      'schema': SyncSnapshotCodec.schemaVersion,
      'appVersion': appVersion,
      'version': version,
      'platform': platform.wireName,
      'deviceId': deviceId,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    };

    final settings = <String, dynamic>{};
    for (final key in prefs.getKeys()) {
      final category = syncCategoryForPreferenceKey(key);
      if (category == null ||
          !config.isCategoryEnabled(category) ||
          _filePathPreferenceKeys.contains(key)) {
        continue;
      }
      final value = prefs.get(key);
      if (value == null) {
        continue;
      }
      settings[key] = _encodePref(value);
    }
    if (settings.isNotEmpty) {
      snapshot['settings'] = settings;
    }

    final configData = await _buildAppConfig(config);
    if (configData.isNotEmpty) {
      snapshot['config'] = configData;
    }

    if (config.isCategoryEnabled(SyncCategory.accounts)) {
      final users = await userDao.getUserList();
      final current = await userDao.getCurrentCookie();
      snapshot['accounts'] = <String, dynamic>{
        'users': <Map<String, dynamic>>[
          for (final user in users)
            <String, dynamic>{
              'id': user.userId,
              'name': user.userName,
              'lastSignInTime': user.lastSignInTime,
              'cookies': <Map<String, String>>[
                for (final cookie in user.cookieList)
                  <String, String>{'k': cookie.key, 'v': cookie.value},
              ],
            },
        ],
        if (current != null)
          'current': <String, dynamic>{
            'userId': current.userId,
            'cookies': <Map<String, String>>[
              for (final cookie in current.cookieList)
                <String, String>{'k': cookie.key, 'v': cookie.value},
            ],
          }
        else
          'current': null,
      };
    }

    if (config.isCategoryEnabled(SyncCategory.progress)) {
      final records = await chapterRecordDao.getAllChapterRecords();
      snapshot['records'] = <Map<String, dynamic>>[
        for (final record in records)
          <String, dynamic>{
            'chapterId': record.chapterId,
            'novelId': record.novelId,
            'mode': record.readingMode.name,
            'position': record.positionJson,
            'userId': record.userId,
          },
      ];
    }

    final files = await _buildFiles(
      config,
      includeFileContents: includeFileContents,
    );
    if (files.isNotEmpty) {
      snapshot['files'] = files;
    }
    return snapshot;
  }

  Future<Map<String, dynamic>> _buildAppConfig(SyncConfig config) async {
    final appSettings = config.isCategoryEnabled(SyncCategory.appSettings);
    final reader = config.isCategoryEnabled(SyncCategory.readerSettings);
    if (!appSettings && !reader) {
      return <String, dynamic>{};
    }
    final entity = await appConfigurationDao.getAppConfiguration();
    if (entity == null) {
      return <String, dynamic>{};
    }
    return <String, dynamic>{
      if (appSettings) 'themeMode': entity.themeMode.name,
      if (appSettings) 'themeColor': entity.themeColor,
      if (reader) 'fontSize': entity.fontSize,
    };
  }

  Future<List<Map<String, dynamic>>> _buildFiles(
    SyncConfig config, {
    bool includeFileContents = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final files = <Map<String, dynamic>>[];
    final entries = <({String key, String directory})>[
      (key: 'reader_font_file', directory: 'reader_fonts'),
      (key: 'ui_font_file', directory: 'app_fonts'),
      (key: 'reader_paper_image', directory: 'reader_paper'),
    ];
    for (final entry in entries) {
      final category = syncCategoryForPreferenceKey(entry.key);
      if (category == null || !config.isCategoryEnabled(category)) {
        continue;
      }
      final path = prefs.getString(entry.key);
      if (path == null || path.isEmpty) {
        continue;
      }
      final file = File(path);
      if (!await file.exists()) {
        continue;
      }
      if (!includeFileContents) {
        files.add(<String, dynamic>{
          'key': entry.key,
          'directory': entry.directory,
          'name': p.basename(path),
          'localPath': path,
        });
        continue;
      }
      final bytes = await file.readAsBytes();
      final encoded = base64Encode(bytes);
      String? compressed;
      if (bytes.length >= _gzipFileThreshold) {
        final gzipped = base64Encode(gzip.encode(bytes));
        if (gzipped.length < encoded.length) {
          compressed = gzipped;
        }
      }
      files.add(<String, dynamic>{
        'key': entry.key,
        'directory': entry.directory,
        'name': p.basename(path),
        if (compressed != null)
          'bytesGzip': compressed
        else
          'bytes': encoded,
      });
    }
    return files;
  }

  /// 大文件（自定义字体/纸张）先 gzip 再进 JSON。旧版客户端不认识这个字段，
  /// 会跳过文件但继续同步其它数据；新版客户端能解压恢复。
  static const int _gzipFileThreshold = 128 * 1024;

  /// 应用远端快照。只应用本机当前勾选的分类；远端缺少某个分类时保留本机。
  Future<void> apply(
    Map<String, dynamic> snapshot, {
    required Set<SyncCategory> enabledCategories,
    bool restoreLoginCookies = true,
    bool Function()? isCancelled,
  }) async {
    void checkCanceled() {
      if (isCancelled?.call() ?? false) {
        throw const SyncCanceledException();
      }
    }

    checkCanceled();
    final settings = snapshot['settings'];
    if (settings is Map) {
      final prefs = await SharedPreferences.getInstance();
      for (final entry in settings.entries) {
        final key = '${entry.key}';
        final category = syncCategoryForPreferenceKey(key);
        if (category == null ||
            !enabledCategories.contains(category) ||
            _filePathPreferenceKeys.contains(key)) {
          continue;
        }
        final value = entry.value;
        if (value is Map) {
          if (key.startsWith(NovelBlacklistStore.keyPrefix)) {
            final remote = value['v'];
            final local = prefs.getString(key);
            await prefs.setString(
              key,
              NovelBlacklistStore.mergeRaw(local, '$remote'),
            );
          } else {
            await _restorePref(prefs, key, Map<String, dynamic>.from(value));
          }
        }
      }
    }

    checkCanceled();
    final config = snapshot['config'];
    if (config is Map) {
      await _applyAppConfig(
        Map<String, dynamic>.from(config),
        enabledCategories: enabledCategories,
      );
    }

    checkCanceled();
    final accounts = snapshot['accounts'];
    if (accounts is Map && enabledCategories.contains(SyncCategory.accounts)) {
      await _applyAccounts(
        Map<String, dynamic>.from(accounts),
        restoreLoginCookies: restoreLoginCookies,
      );
    }

    checkCanceled();
    if (enabledCategories.contains(SyncCategory.progress)) {
      final records = snapshot['records'];
      if (records is List) {
        await _applyRecords(records, isCancelled: isCancelled);
      }
    }

    checkCanceled();
    final files = snapshot['files'];
    if (files is List) {
      await _applyFiles(
        files,
        enabledCategories,
        isCancelled: isCancelled,
      );
    }
    checkCanceled();
  }

  Future<void> _applyAppConfig(
    Map<String, dynamic> config, {
    required Set<SyncCategory> enabledCategories,
  }) async {
    final entity = await appConfigurationDao.getAppConfiguration();
    if (entity == null) {
      return;
    }
    final appSettings = enabledCategories.contains(SyncCategory.appSettings);
    final reader = enabledCategories.contains(SyncCategory.readerSettings);
    var next = entity;
    if (appSettings) {
      final modeName = '${config['themeMode'] ?? ''}';
      final themeMode = ThemeMode.values.where((mode) => mode.name == modeName);
      if (themeMode.isNotEmpty) {
        next = next.copyWith(themeMode: themeMode.first);
      }
      final themeColor = _asInt(config['themeColor']);
      if (themeColor != null) {
        next = next.copyWith(themeColor: themeColor);
      }
    }
    if (reader) {
      final fontSize = _asInt(config['fontSize']);
      if (fontSize != null) {
        next = next.copyWith(fontSize: fontSize);
        readerFontSizeNotifier.value = fontSize;
      }
    }
    if (next != entity) {
      await appConfigurationDao.putAppConfiguration(next);
    }
  }

  Future<void> _applyAccounts(
    Map<String, dynamic> accounts, {
    required bool restoreLoginCookies,
  }) async {
    final previousUsers = await userDao.getUserList();
    final previousCurrent = await userDao.getCurrentCookie();

    final users = accounts['users'];
    final remoteUsers = <UserEntity>[];
    if (users is List) {
      for (final item in users) {
        if (item is! Map) {
          continue;
        }
        final entity = _userFromJson(Map<String, dynamic>.from(item));
        if (entity != null) {
          remoteUsers.add(entity);
        }
      }
    }

    var usableLocalUserIds = const <int>{};
    if (restoreLoginCookies &&
        (previousUsers.isNotEmpty || previousCurrent != null)) {
      try {
        usableLocalUserIds = await _loginSessionValidator.usableUserIds(
          users: previousUsers,
          current: previousCurrent,
        );
      } catch (error) {
        _log('validate local logins failed: $error');
      }
      _log(
        'validate local logins: usable=${usableLocalUserIds.length} '
        'of=${previousUsers.length}',
      );
    }

    final currentJson = accounts['current'];
    CurrentCookieEntity? remoteCurrent;
    if (currentJson is Map) {
      final userId = _asInt(currentJson['userId']);
      if (userId != null) {
        remoteCurrent = CurrentCookieEntity(
          userId: userId,
          cookieList: _cookiesFromJson(currentJson['cookies']),
        );
      }
    }
    final plan = planLoginRestore(
      remoteUsers: remoteUsers,
      remoteCurrent: remoteCurrent,
      localUsers: previousUsers,
      localCurrent: previousCurrent,
      usableLocalUserIds: usableLocalUserIds,
      restoreLoginCookies: restoreLoginCookies,
    );
    final plannedIds = plan.users.map((user) => user.userId).toSet();
    final currentUsers = await userDao.getUserList();
    for (final local in currentUsers) {
      if (!plannedIds.contains(local.userId)) {
        await userDao.deleteUser(local.userId);
      }
    }
    for (final user in plan.users) {
      await userDao.putUser(user);
    }

    await userDao.clearCurrentCookie();
    if (plan.current != null) {
      await userDao.putCurrentCookie(plan.current!);
    }

    var restored = false;
    try {
      restored = await getIt<UserRepository>().activateImportedAccount();
    } catch (error) {
      _log('apply accounts activation failed: $error');
    }
    // 远端当前账号是一段实际的新账号数据，却恢复不出 Cookie（例如旧版本
    // 导入 bug 会把它清空），不能覆盖本机仍有效的登录状态。关闭登录 Cookie
    // 还原时本来就不复制远端 Cookie，恢复失败不代表账号数据不能应用。
    if (remoteCurrent != null && !restored && restoreLoginCookies) {
      await _restoreAccounts(previousUsers, previousCurrent);
      _log('apply accounts failed; restored previous account');
    }
  }

  Future<void> _restoreAccounts(
    List<UserEntity> users,
    CurrentCookieEntity? current,
  ) async {
    final appliedUsers = await userDao.getUserList();
    for (final user in appliedUsers) {
      await userDao.deleteUser(user.userId);
    }
    for (final user in users) {
      await userDao.putUser(user);
    }
    await userDao.clearCurrentCookie();
    if (current != null) {
      await userDao.putCurrentCookie(current);
    }
    await resetCookieManager();
    getIt<ProfileRepository>().clearCache();
  }

  Future<void> _applyRecords(
    List<dynamic> records, {
    bool Function()? isCancelled,
  }) async {
    if (isCancelled?.call() ?? false) {
      throw const SyncCanceledException();
    }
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
          positionJson: item['position'] is String
              ? item['position'] as String
              : null,
          userId: userId,
        ),
      );
    }
    if (isCancelled?.call() ?? false) {
      throw const SyncCanceledException();
    }
    await chapterRecordDao.clearChapterRecords();
    if (restored.isNotEmpty) {
      await chapterRecordDao.putAllChapterRecords(restored);
    }
  }

  Future<void> _applyFiles(
    List<dynamic> files,
    Set<SyncCategory> enabledCategories, {
    bool Function()? isCancelled,
  }) async {
    final support = await getApplicationSupportDirectory();
    final prefs = PreferencesRepository();
    var restoredPaper = false;
    for (final item in files) {
      if (isCancelled?.call() ?? false) {
        throw const SyncCanceledException();
      }
      if (item is! Map) {
        continue;
      }
      final key = '${item['key'] ?? ''}';
      final category = syncCategoryForPreferenceKey(key);
      if (category == null || !enabledCategories.contains(category)) {
        continue;
      }
      final directoryName = '${item['directory'] ?? ''}';
      final name = p.basename('${item['name'] ?? ''}');
      final encoded = item['bytes'];
      final encodedGzip = item['bytesGzip'];
      if (name.isEmpty || (encoded is! String && encodedGzip is! String)) {
        continue;
      }
      Uint8List? bytes;
      if (encoded is String) {
        bytes = _tryBase64Decode(encoded);
      } else if (encodedGzip is String) {
        final compressed = _tryBase64Decode(encodedGzip);
        if (compressed != null) {
          try {
            bytes = Uint8List.fromList(gzip.decode(compressed));
          } catch (_) {
            _log('decode gzip file $key failed');
            continue;
          }
        }
      }
      if (bytes == null) {
        _log('decode file $key failed');
        continue;
      }
      if (directoryName == 'reader_fonts') {
        final path = await importReaderFontFile(bytes, name);
        if (path != null) {
          await prefs.setReaderFontFilePath(path);
        }
      } else if (directoryName == 'app_fonts') {
        final path = await importUiFontFile(bytes, name);
        if (path != null) {
          await prefs.setUiFontFilePath(path);
        }
      } else if (directoryName == 'reader_paper') {
        final dir = Directory(p.join(support.path, 'reader_paper'));
        await dir.create(recursive: true);
        final target = File(p.join(dir.path, name));
        await target.writeAsBytes(bytes, flush: true);
        await prefs.setReaderPaperImage(target.path);
        restoredPaper = true;
      }
    }
    if (enabledCategories.contains(SyncCategory.fonts)) {
      readerFontFamilyNotifier.value = prefs.readerFontFamily;
      uiFontFamilyNotifier.value = prefs.uiFontFamily;
      await loadCustomReaderFont(prefs);
      await loadCustomUiFont(prefs);
    }
    if (restoredPaper) {
      final path = prefs.readerPaperImage;
      if (path != null) {
        final stats = await paperImageStats(path);
        final paper = ReaderPaper.load(prefs);
        await paper
            .copyWith(
              imageIsDark: stats.luminance < 0.45,
              imageColor: stats.color,
            )
            .save(prefs);
        readerPaperRevision.value++;
      }
    }
  }

  static UserEntity? _userFromJson(Map<String, dynamic> json) {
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

  static Map<String, dynamic> _encodePref(Object value) {
    if (value is bool) {
      return <String, dynamic>{'t': 'b', 'v': value};
    }
    if (value is int) {
      return <String, dynamic>{'t': 'i', 'v': value};
    }
    if (value is double) {
      return <String, dynamic>{'t': 'd', 'v': value};
    }
    if (value is List) {
      return <String, dynamic>{
        't': 'l',
        'v': <String>[for (final item in value) '$item'],
      };
    }
    return <String, dynamic>{'t': 's', 'v': '$value'};
  }

  static Future<void> _restorePref(
    SharedPreferences prefs,
    String key,
    Map<String, dynamic> value,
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
          await prefs.setStringList(key, <String>[for (final item in raw) '$item']);
        }
      default:
        await prefs.setString(key, '$raw');
    }
  }

  static Uint8List? _tryBase64Decode(String encoded) {
    try {
      return base64Decode(encoded);
    } catch (_) {
      _log('decode base64 failed');
      return null;
    }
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

  static void _log(String message) {
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().w(message);
    }
  }
}

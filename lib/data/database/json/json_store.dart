import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:masiro/data/database/entity/app_configuration_entity.dart';
import 'package:masiro/data/database/entity/chapter_record_entity.dart';
import 'package:masiro/data/database/entity/current_cookie_entity.dart';
import 'package:masiro/data/database/entity/user_entity.dart';
import 'package:masiro/misc/constant.dart';
import 'package:path/path.dart' as p;

/// 纯 Dart 的本地存储，只给 HarmonyOS NEXT 用。
///
/// 鸿蒙没有 Isar 的原生库，而本地数据量很小（账号、阅读记录、配置），
/// 所以用「内存 + 单个 JSON 文件」实现同样的读写语义，避免再引入数据库依赖。
///
/// 只在鸿蒙（`isOhos`）下被 DAO 调用；其它平台仍然走 Isar。
class JsonStore {
  JsonStore._();

  static final JsonStore instance = JsonStore._();

  final Map<int, UserEntity> _users = {};
  CurrentCookieEntity? _currentCookie;
  final List<ChapterRecordEntity> _chapterRecords = [];
  AppConfigurationEntity? _appConfiguration;

  int _nextId = 1;
  String? _directory;
  bool _loaded = false;
  Future<void>? _loading;

  /// 由 `get_it.dart` 在鸿蒙平台启动时调用，传入应用支持目录。
  Future<void> init(String directory) async {
    _directory = directory;
    await _ensureLoaded();
  }

  File? get _file {
    final directory = _directory;
    if (directory == null) {
      return null;
    }
    return File(p.join(directory, 'masiro_store.json'));
  }

  Future<void> _ensureLoaded() async {
    if (_loaded) {
      return;
    }
    final pending = _loading;
    if (pending != null) {
      return pending;
    }
    _loading = _load();
    await _loading;
    _loading = null;
    _loaded = true;
  }

  Future<void> _load() async {
    final file = _file;
    if (file == null || !file.existsSync()) {
      return;
    }
    try {
      final data = jsonDecode(await file.readAsString());
      if (data is! Map<String, dynamic>) {
        return;
      }
      final users = data['users'];
      if (users is List) {
        for (final item in users) {
          if (item is Map<String, dynamic>) {
            final entity = _userFromJson(item);
            _users[entity.userId] = entity;
          }
        }
      }
      final currentCookie = data['currentCookie'];
      if (currentCookie is Map<String, dynamic>) {
        _currentCookie = _cookieFromJson(currentCookie);
      }
      final records = data['chapterRecords'];
      if (records is List) {
        for (final item in records) {
          if (item is Map<String, dynamic>) {
            _chapterRecords.add(_recordFromJson(item));
          }
        }
      }
      final configuration = data['appConfiguration'];
      if (configuration is Map<String, dynamic>) {
        _appConfiguration = _configurationFromJson(configuration);
      }
      _nextId = (data['nextId'] as num?)?.toInt() ?? _computeNextId();
    } catch (_) {
      // 文件损坏时从空库开始，避免启动崩溃。
      _users.clear();
      _chapterRecords.clear();
      _currentCookie = null;
      _appConfiguration = null;
    }
  }

  int _computeNextId() {
    var maxId = 0;
    for (final record in _chapterRecords) {
      if (record.id > maxId) {
        maxId = record.id;
      }
    }
    if ((_appConfiguration?.id ?? 0) > maxId) {
      maxId = _appConfiguration!.id;
    }
    return maxId + 1;
  }

  Future<void> _save() async {
    final file = _file;
    if (file == null) {
      return;
    }
    final data = <String, dynamic>{
      'nextId': _nextId,
      'users': _users.values.map(_userToJson).toList(),
      'chapterRecords': _chapterRecords.map(_recordToJson).toList(),
      if (_currentCookie != null) 'currentCookie': _cookieToJson(_currentCookie!),
      if (_appConfiguration != null)
        'appConfiguration': _configurationToJson(_appConfiguration!),
    };
    try {
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(data));
    } catch (_) {
      // 写盘失败不影响本次会话。
    }
  }

  // ---------------------------------------------------------------- users

  Future<UserEntity?> getUser(int userId) async {
    await _ensureLoaded();
    return _users[userId];
  }

  Future<int> putUser(UserEntity entity) async {
    await _ensureLoaded();
    _users[entity.userId] = entity;
    await _save();
    return entity.userId;
  }

  Future<bool> deleteUser(int userId) async {
    await _ensureLoaded();
    final removed = _users.remove(userId) != null;
    if (removed) {
      await _save();
    }
    return removed;
  }

  Future<List<UserEntity>> getUserList() async {
    await _ensureLoaded();
    return _users.values.toList();
  }

  Future<CurrentCookieEntity?> getCurrentCookie() async {
    await _ensureLoaded();
    return _currentCookie;
  }

  Future<UserEntity?> getCurrentUser() async {
    final cookie = await getCurrentCookie();
    if (cookie == null) {
      return null;
    }
    return getUser(cookie.userId);
  }

  Future<int> putCurrentCookie(CurrentCookieEntity entity) async {
    await _ensureLoaded();
    final id = entity.id == _isarAutoIncrementId
        ? (_currentCookie?.id ?? _nextId++)
        : entity.id;
    _currentCookie = entity.copyWith(id: id);
    await _save();
    return id;
  }

  Future<void> clearCurrentCookie() async {
    await _ensureLoaded();
    _currentCookie = null;
    await _save();
  }

  Future<String?> getCurrentUserCookie(String key) async {
    final cookie = await getCurrentCookie();
    return cookie?.cookieList.where((item) => item.key == key).firstOrNull?.value;
  }

  Future<void> putCurrentUserCookie(String key, String? value) async {
    await _ensureLoaded();
    final cookie = _currentCookie;
    final cookies = cookie?.cookieList ?? <KeyValuePair>[];
    final filtered = cookies.where((item) => item.key != key).toList();
    if (value != null) {
      filtered.add(keyValuePair(key, value));
    }
    final userId = cookie?.userId ?? defaultUserId;
    final id = cookie?.id ?? _nextId++;
    _currentCookie = CurrentCookieEntity(
      id: id,
      userId: userId,
      cookieList: filtered,
    );
    final user = _users[userId];
    if (user != null) {
      _users[userId] = user.copyWith(cookieList: filtered);
    }
    await _save();
  }

  // ------------------------------------------------------- chapter records

  Future<ChapterRecordEntity?> getChapterRecord(int id) async {
    await _ensureLoaded();
    return _chapterRecords.where((item) => item.id == id).firstOrNull;
  }

  Future<int> putChapterRecord(ChapterRecordEntity record) async {
    await _ensureLoaded();
    final id = record.id == _isarAutoIncrementId ? _nextId++ : record.id;
    final saved = _copyRecord(record, id);
    final index = _chapterRecords.indexWhere((item) => item.id == id);
    if (index >= 0) {
      _chapterRecords[index] = saved;
    } else {
      _chapterRecords.add(saved);
    }
    await _save();
    return id;
  }

  Future<List<int>> putAllChapterRecords(
    List<ChapterRecordEntity> records,
  ) async {
    final ids = <int>[];
    for (final record in records) {
      ids.add(await putChapterRecord(record));
    }
    return ids;
  }

  Future<ChapterRecordEntity?> findChapterRecord(
    int userId,
    int chapterId,
    ChapterReadingMode readingMode,
  ) async {
    await _ensureLoaded();
    return _chapterRecords
        .where(
          (item) =>
              item.userId == userId &&
              item.chapterId == chapterId &&
              item.readingMode == readingMode,
        )
        .firstOrNull;
  }

  Future<List<ChapterRecordEntity>> getAllChapterRecords() async {
    await _ensureLoaded();
    return List<ChapterRecordEntity>.from(_chapterRecords);
  }

  Future<void> clearChapterRecords() async {
    await _ensureLoaded();
    _chapterRecords.clear();
    await _save();
  }

  /// 查询/写入后返回的实体需要带真实 id（Isar 的 `put` 也会回填）。
  ChapterRecordEntity _copyRecord(ChapterRecordEntity record, int id) {
    final copy = ChapterRecordEntity(
      id: id,
      chapterId: record.chapterId,
      novelId: record.novelId,
      progress: record.progress,
      readingMode: record.readingMode,
      positionJson: record.positionJson,
      userId: record.userId,
    );
    return copy;
  }

  // -------------------------------------------------------- app config

  Future<AppConfigurationEntity?> getAppConfiguration() async {
    await _ensureLoaded();
    return _appConfiguration;
  }

  Future<int> putAppConfiguration(AppConfigurationEntity entity) async {
    await _ensureLoaded();
    final id = entity.id == _isarAutoIncrementId
        ? (_appConfiguration?.id ?? _nextId++)
        : entity.id;
    _appConfiguration = entity.copyWith(id: id);
    await _save();
    return id;
  }

  // ------------------------------------------------------------ encoding

  Map<String, dynamic> _userToJson(UserEntity entity) => {
    'userId': entity.userId,
    'userName': entity.userName,
    'lastSignInTime': entity.lastSignInTime,
    'cookies': {
      for (final item in entity.cookieList) item.key: item.value,
    },
  };

  UserEntity _userFromJson(Map<String, dynamic> json) => UserEntity(
    userId: (json['userId'] as num?)?.toInt() ?? defaultUserId,
    userName: json['userName'] as String? ?? '',
    lastSignInTime: (json['lastSignInTime'] as num?)?.toInt() ?? 0,
    cookieList: _cookiesFromJson(json['cookies']),
  );

  Map<String, dynamic> _cookieToJson(CurrentCookieEntity entity) => {
    'id': entity.id,
    'userId': entity.userId,
    'cookies': {
      for (final item in entity.cookieList) item.key: item.value,
    },
  };

  CurrentCookieEntity _cookieFromJson(Map<String, dynamic> json) =>
      CurrentCookieEntity(
        id: (json['id'] as num?)?.toInt() ?? 0,
        userId: (json['userId'] as num?)?.toInt() ?? defaultUserId,
        cookieList: _cookiesFromJson(json['cookies']),
      );

  List<KeyValuePair> _cookiesFromJson(Object? raw) {
    if (raw is! Map) {
      return const [];
    }
    return raw.entries
        .map((item) => keyValuePair('${item.key}', '${item.value}'))
        .toList();
  }

  Map<String, dynamic> _recordToJson(ChapterRecordEntity entity) => {
    'id': entity.id,
    'chapterId': entity.chapterId,
    'novelId': entity.novelId,
    'progress': entity.progress,
    'readingMode': entity.readingMode.name,
    'positionJson': entity.positionJson,
    'userId': entity.userId,
  };

  ChapterRecordEntity _recordFromJson(Map<String, dynamic> json) =>
      ChapterRecordEntity(
        id: (json['id'] as num?)?.toInt() ?? 0,
        chapterId: (json['chapterId'] as num?)?.toInt() ?? 0,
        novelId: (json['novelId'] as num?)?.toInt() ?? 0,
        progress: (json['progress'] as num?)?.toInt() ?? 0,
        readingMode: ChapterReadingMode.values.firstWhere(
          (mode) => mode.name == json['readingMode'],
          orElse: () => ChapterReadingMode.scroll,
        ),
        positionJson: json['positionJson'] as String?,
        userId: (json['userId'] as num?)?.toInt() ?? defaultUserId,
      );

  Map<String, dynamic> _configurationToJson(AppConfigurationEntity entity) => {
    'id': entity.id,
    'dbVersion': entity.dbVersion,
    'themeMode': entity.themeMode.name,
    'themeColor': entity.themeColor,
    'fontSize': entity.fontSize,
  };

  AppConfigurationEntity _configurationFromJson(Map<String, dynamic> json) =>
      AppConfigurationEntity(
        id: (json['id'] as num?)?.toInt() ?? 0,
        dbVersion: (json['dbVersion'] as num?)?.toInt() ?? 0,
        themeMode: ThemeMode.values.firstWhere(
          (mode) => mode.name == json['themeMode'],
          orElse: () => ThemeMode.system,
        ),
        themeColor:
            (json['themeColor'] as num?)?.toInt() ?? defaultThemeColor,
        fontSize: (json['fontSize'] as num?)?.toInt() ?? defaultFontSize,
      );
}

/// 与 `Isar.autoIncrement` 等值：JSON 实现里用它判断「需要分配新 id」。
const int _isarAutoIncrementId = -9223372036854775808;

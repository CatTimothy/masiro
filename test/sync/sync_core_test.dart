import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/sync/sync_config.dart';
import 'package:masiro/data/sync/sync_crypto.dart';
import 'package:masiro/data/sync/sync_file.dart';
import 'package:masiro/data/sync/sync_local_store.dart';
import 'package:masiro/data/sync/sync_snapshot.dart';
import 'package:masiro/data/sync/sync_types.dart';
import 'package:masiro/data/sync/webdav_client.dart';
import 'package:masiro/l10n/app_localizations_zh.dart';
import 'package:masiro/misc/sync_l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('sync config', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    test('默认配置启用基础分类并关闭敏感/大文件分类', () async {
      final config = await const SyncConfigStore().load();
      expect(config.mode, WebDavSyncMode.realtime);
      expect(config.retentionMode, WebDavRetentionMode.allPlatforms);
      expect(config.retentionAll, SyncConfig.defaultRetention);
      expect(config.isCategoryEnabled(SyncCategory.appSettings), isTrue);
      expect(config.isCategoryEnabled(SyncCategory.progress), isTrue);
      expect(config.isCategoryEnabled(SyncCategory.accounts), isFalse);
      expect(config.isCategoryEnabled(SyncCategory.fonts), isFalse);
      expect(config.isCategoryEnabled(SyncCategory.paper), isFalse);
      expect(config.restoreLoginCookies, isTrue);
    });

    test('保存后重新读取配置与范围', () async {
      const store = SyncConfigStore();
      final next = const SyncConfig().copyWith(
        url: 'https://example.com/dav/',
        username: 'user',
        password: 'pass',
        syncPassword: 'sync-secret',
        mode: WebDavSyncMode.dataSaver,
        retentionMode: WebDavRetentionMode.perPlatform,
        retentionAll: 12,
        retentionPerPlatform: const <SyncPlatform, int>{
          SyncPlatform.android: 4,
          SyncPlatform.windows: 6,
        },
        enabledCategories: const <SyncCategory>{
          SyncCategory.appSettings,
          SyncCategory.accounts,
        },
        restoreLoginCookies: false,
      );
      await store.save(next);
      final loaded = await store.load();
      expect(loaded.url, 'https://example.com/dav/');
      expect(loaded.syncPassword, 'sync-secret');
      expect(loaded.mode, WebDavSyncMode.dataSaver);
      expect(loaded.retentionMode, WebDavRetentionMode.perPlatform);
      expect(loaded.retentionFor(SyncPlatform.android), 4);
      expect(loaded.retentionFor(SyncPlatform.windows), 6);
      expect(loaded.retentionFor(SyncPlatform.linux), 12);
      expect(loaded.enabledCategories, contains(SyncCategory.accounts));
      expect(loaded.enabledCategories, isNot(contains(SyncCategory.fonts)));
      expect(loaded.restoreLoginCookies, isFalse);
    });
  });

  group('sync category mapping', () {
    test('WebDAV 配置和设备状态不参与同步', () {
      expect(syncCategoryForPreferenceKey('webdav_url'), isNull);
      expect(syncCategoryForPreferenceKey('webdav_sync_password'), isNull);
      expect(syncCategoryForPreferenceKey('last_update_check'), isNull);
      expect(syncCategoryForPreferenceKey('version'), isNull);
    });

    test('通知可见设置归入应用设置，运行状态保持本机', () {
      expect(
        syncCategoryForPreferenceKey('notice_push_enabled'),
        SyncCategory.appSettings,
      );
      expect(
        syncCategoryForPreferenceKey('notice_push_interval_minutes'),
        SyncCategory.appSettings,
      );
      expect(
        syncCategoryForPreferenceKey('notice_background_keepalive'),
        isNull,
      );
      expect(
        isLocalBackupExcludedPreferenceKey('notice_background_keepalive'),
        isTrue,
      );
      expect(
        isLocalBackupExcludedPreferenceKey('ohos_background_download'),
        isTrue,
      );
      expect(
        syncCategoryForPreferenceKey('desktop_autostart'),
        isNull,
      );
      expect(
        isLocalBackupExcludedPreferenceKey('desktop_autostart'),
        isTrue,
      );
      expect(
        syncCategoryForPreferenceKey('notice_push_state_v1_155185'),
        isNull,
      );
      expect(
        syncCategoryForPreferenceKey('notice_push_app_foreground'),
        isNull,
      );
    });

    test('阅读历史、搜索历史和进度分类', () {
      expect(
        syncCategoryForPreferenceKey('reading_history'),
        SyncCategory.readingHistory,
      );
      expect(
        syncCategoryForPreferenceKey('search_history'),
        SyncCategory.searchHistory,
      );
      expect(
        syncCategoryForPreferenceKey('open_history_v2_1'),
        SyncCategory.readingHistory,
      );
      expect(
        syncCategoryForPreferenceKey('reading_records_v2_1'),
        SyncCategory.progress,
      );
      expect(
        syncCategoryForPreferenceKey('novel_meta_v2_1_2'),
        isNull,
      );
      expect(
        syncCategoryForPreferenceKey('last_read_chapter_1_2'),
        SyncCategory.progress,
      );
      expect(
        syncCategoryForPreferenceKey('reader_liked_12'),
        SyncCategory.progress,
      );
    });

    test('字体与纸张分类', () {
      expect(
        syncCategoryForPreferenceKey('reader_font_file'),
        SyncCategory.fonts,
      );
      expect(
        syncCategoryForPreferenceKey('reader_paper_mode'),
        SyncCategory.paper,
      );
      expect(
        syncCategoryForPreferenceKey('reader_page_turn'),
        SyncCategory.readerSettings,
      );
    });
  });

  group('sync file names and retention', () {
    test('文件名带日期、版本和平台', () {
      final name = SyncFileNames.build(
        version: 7,
        platform: SyncPlatform.android,
        now: DateTime.utc(2026, 12, 18),
      );
      expect(name.endsWith('-7.android.masiro'), isTrue);
      final parsed = SyncFileNames.parse(name);
      expect(parsed, isNotNull);
      expect(parsed!.version, 7);
      expect(parsed.platform, SyncPlatform.android);
    });

    test('版本号递增基于远端最大值', () {
      expect(
        SyncFileNames.nextVersion(localVersion: 3, remoteMaxVersion: 9),
        10,
      );
      expect(
        SyncFileNames.nextVersion(localVersion: 12, remoteMaxVersion: 9),
        13,
      );
    });

    test('按平台保留，latest 不参与解析', () {
      final files = <RemoteSyncFile>[
        for (var i = 1; i <= 4; i++)
          RemoteSyncFile(
            fileName: '1-$i.android.masiro',
            version: i,
            platform: SyncPlatform.android,
            day: 1,
          ),
        for (var i = 1; i <= 2; i++)
          RemoteSyncFile(
            fileName: '1-$i.win.masiro',
            version: i + 10,
            platform: SyncPlatform.windows,
            day: 1,
          ),
      ];
      final deleted = SyncFileNames.filesToDelete(
        files,
        mode: WebDavRetentionMode.allPlatforms,
        allPlatformsCount: 2,
        perPlatformCount: (_) => 2,
      );
      expect(deleted.length, 2);
      expect(
        deleted.every((file) => file.platform == SyncPlatform.android),
        isTrue,
      );
      expect(SyncFileNames.parse('latest.masiro'), isNull);
    });
  });

  group('encryption and snapshot codec', () {
    test('快照加密后能用同一同步密码还原', () {
      final snapshot = <String, dynamic>{
        'app': 'masiro',
        'format': SyncSnapshotCodec.formatName,
        'schema': SyncSnapshotCodec.schemaVersion,
        'version': 3,
      };
      final encrypted = SyncSnapshotCodec.encode(snapshot, 'secret');
      expect(SyncCrypto.looksEncrypted(encrypted), isTrue);
      final decoded = SyncSnapshotCodec.decode(encrypted, 'secret');
      expect(decoded['version'], 3);
    });

    test('二进制单文件快照内嵌全部资源并可兼容旧文本快照', () {
      final raw = Uint8List.fromList(List<int>.generate(4096, (i) => i % 251));
      final gz = Uint8List.fromList(gzip.encode(raw));
      final snapshot = <String, dynamic>{
        'app': 'masiro',
        'format': SyncSnapshotCodec.formatName,
        'schema': SyncSnapshotCodec.schemaVersion,
        'version': 5,
        'files': <Map<String, dynamic>>[
          <String, dynamic>{
            'key': 'reader_font_file',
            'directory': 'reader_fonts',
            'name': 'font.ttf',
            'bytes': base64Encode(raw),
          },
          <String, dynamic>{
            'key': 'reader_paper_image',
            'directory': 'reader_paper',
            'name': 'paper.jpg',
            'bytesGzip': base64Encode(gz),
          },
        ],
      };
      final binary = SyncSnapshotCodec.encodeBinary(snapshot, 'secret');
      expect(SyncCrypto.looksEncryptedBytes(binary), isTrue);
      final decoded = SyncSnapshotCodec.decodeBytes(binary, 'secret');
      final files = decoded['files'] as List;
      expect(base64Decode((files[0] as Map)['bytes'] as String), raw);
      expect(
        gzip.decode(base64Decode((files[1] as Map)['bytesGzip'] as String)),
        raw,
      );
      expect(
        () => SyncSnapshotCodec.decodeBytes(binary, 'wrong'),
        throwsA(isA<SyncSnapshotFormatException>()),
      );

      final text = SyncSnapshotCodec.encode(snapshot, 'secret');
      final old = SyncSnapshotCodec.decodeBytes(
        Uint8List.fromList(utf8.encode(text)),
        'secret',
      );
      expect((old['files'] as List).length, 2);
    });

    test('备份快照只带本地文件路径，由编码器读取并移除路径', () {
      final directory = Directory.systemTemp.createTempSync('masiro-sync-test-');
      addTearDown(() => directory.deleteSync(recursive: true));
      final raw = Uint8List.fromList(List<int>.generate(4096, (i) => i % 251));
      final file = File('${directory.path}/font.ttf')
        ..writeAsBytesSync(raw);
      final snapshot = <String, dynamic>{
        'app': 'masiro',
        'format': SyncSnapshotCodec.formatName,
        'schema': SyncSnapshotCodec.schemaVersion,
        'version': 6,
        'files': <Map<String, dynamic>>[
          <String, dynamic>{
            'key': 'reader_font_file',
            'directory': 'reader_fonts',
            'name': 'font.ttf',
            'localPath': file.path,
          },
        ],
      };
      final binary = SyncSnapshotCodec.encodeBinaryFromLocalFiles(
        snapshot,
        'secret',
      );
      final decoded = SyncSnapshotCodec.decodeBytes(binary, 'secret');
      final files = decoded['files'] as List;
      final meta = files.single as Map;
      expect(meta.containsKey('localPath'), isFalse);
      expect(base64Decode(meta['bytes'] as String), raw);
    });

    test('大文件经 gzip 后资源长度按压缩后大小计算，可正常解码', () {
      final directory = Directory.systemTemp.createTempSync('masiro-sync-test-');
      addTearDown(() => directory.deleteSync(recursive: true));
      final raw = Uint8List.fromList(
        List<int>.filled(200 * 1024, 65),
      );
      final file = File('${directory.path}/font.ttf')
        ..writeAsBytesSync(raw);
      final snapshot = <String, dynamic>{
        'app': 'masiro',
        'format': SyncSnapshotCodec.formatName,
        'schema': SyncSnapshotCodec.schemaVersion,
        'version': 7,
        'files': <Map<String, dynamic>>[
          <String, dynamic>{
            'key': 'reader_font_file',
            'directory': 'reader_fonts',
            'name': 'font.ttf',
            'localPath': file.path,
          },
        ],
      };
      final binary = SyncSnapshotCodec.encodeBinaryFromLocalFiles(
        snapshot,
        'secret',
      );
      final decoded = SyncSnapshotCodec.decodeBytes(binary, 'secret');
      final meta = (decoded['files'] as List).single as Map;
      expect(meta['assetGzip'], isTrue);
      final stored = base64Decode(meta['bytesGzip'] as String);
      expect((meta['assetBytes'] as num).toInt(), stored.length);
      expect(gzip.decode(stored), raw);
    });

    test('错误同步密码不能解密', () {
      final encrypted = SyncSnapshotCodec.encode(
        <String, dynamic>{
          'app': 'masiro',
          'format': SyncSnapshotCodec.formatName,
          'schema': SyncSnapshotCodec.schemaVersion,
        },
        'secret',
      );
      expect(
        () => SyncSnapshotCodec.decode(encrypted, 'wrong'),
        throwsA(isA<SyncSnapshotFormatException>()),
      );
    });
  });

  group('local sync store', () {
    test('状态和日志可保存、读取并限制日志数量', () async {
      final directory = await Directory.systemTemp.createTemp('masiro-sync');
      try {
        final store = SyncLocalStore(directory: directory);
        final localChangeAt = DateTime.utc(2026, 12, 18, 9, 30);
        await store.saveState(
          SyncState(
            version: 5,
            pendingChanges: true,
            deviceId: 'device-1',
            pendingPublishFileName: '1-6.android.masiro',
            pendingPublishSize: 12345,
            lastLocalChangeAt: localChangeAt,
          ),
        );
        final loaded = await store.loadState();
        expect(loaded.version, 5);
        expect(loaded.pendingChanges, isTrue);
        expect(loaded.deviceId, 'device-1');
        expect(loaded.pendingPublishFileName, '1-6.android.masiro');
        expect(loaded.pendingPublishSize, 12345);
        expect(loaded.lastLocalChangeAt, localChangeAt);

        for (var i = 0; i < SyncLocalStore.maxLogEntries + 5; i++) {
          await store.addLog(
            SyncLogEntry(
              time: DateTime.utc(2026, 12, 18),
              action: 'sync',
              trigger: 'manual',
              direction: 'check',
              success: true,
              durationMs: i,
            ),
          );
        }
        final logs = await store.loadLogs();
        expect(logs.length, SyncLocalStore.maxLogEntries);
        await store.clearLogs();
        expect(await store.loadLogs(), isEmpty);
      } finally {
        await directory.delete(recursive: true);
      }
    });

    test('同步日志字段可保存，旧版原始错误文本不会被保留', () {
      final legacy = SyncLogEntry.fromJson(<String, dynamic>{
        'time': '2026-12-18T00:00:00.000Z',
        'action': 'sync',
        'trigger': 'manual',
        'direction': 'upload',
        'success': false,
        'error': 'Authorization: Basic user:password',
        'state': 'failed',
      });
      expect(legacy.errorKind, 'unknown');
      expect(jsonEncode(legacy.toJson()), isNot(contains('password')));

      final entry = SyncLogEntry(
        time: DateTime.utc(2026, 12, 18),
        state: 'uploaded',
        action: 'sync',
        trigger: 'manual',
        direction: 'upload',
        success: true,
        remoteCount: 2,
        itemCount: 3,
        localVersion: 4,
        remoteVersion: 5,
        mode: 'realtime',
        category: 'progress',
        errorKind: 'auth',
      );
      final json = entry.toJson();
      expect(json['state'], 'uploaded');
      expect(json['remoteCount'], 2);
      expect(json['itemCount'], 3);
      expect(json['localVersion'], 4);
      expect(json['remoteVersion'], 5);
      expect(json['mode'], 'realtime');
      expect(json['category'], 'progress');
      expect(json['errorKind'], 'auth');
      expect(json.containsKey('error'), isFalse);
    });

    test('加载旧日志文件时会清理原始错误文本', () async {
      final directory = await Directory.systemTemp.createTemp('masiro-logs');
      try {
        final file = File('${directory.path}/webdav_sync_logs.json');
        await file.writeAsString(
          jsonEncode(<Map<String, Object>>[
            <String, Object>{
              'time': '2026-12-18T00:00:00.000Z',
              'action': 'sync',
              'trigger': 'manual',
              'direction': 'upload',
              'success': false,
              'error': 'Authorization: Basic user:password',
            },
          ]),
        );
        final store = SyncLocalStore(directory: directory);
        final logs = await store.loadLogs();
        expect(logs.single.errorKind, 'unknown');
        final rewritten = await file.readAsString();
        expect(rewritten, isNot(contains('password')));
        expect(rewritten, isNot(contains('Authorization')));
      } finally {
        await directory.delete(recursive: true);
      }
    });
  });

  group('同步方向策略（VeneraX）', () {
    test('本机有 pending 但落后远端时，自动路径先下载远端', () {
      expect(
        decideSyncDirection(
          pendingChanges: true,
          remoteEmpty: false,
          localVersion: 5,
          remoteMaxVersion: 7,
        ),
        SyncDirection.download,
      );
    });

    test('本机不落后且 pending 时上传', () {
      for (final local in <int>[7, 8]) {
        expect(
          decideSyncDirection(
            pendingChanges: true,
            remoteEmpty: false,
            localVersion: local,
            remoteMaxVersion: 7,
          ),
          SyncDirection.upload,
        );
      }
    });

    test('本机干净且远端更高才下载', () {
      expect(
        decideSyncDirection(
          pendingChanges: false,
          remoteEmpty: false,
          localVersion: 5,
          remoteMaxVersion: 7,
        ),
        SyncDirection.download,
      );
    });

    test('本机干净且版本相同不需要同步', () {
      expect(
        decideSyncDirection(
          pendingChanges: false,
          remoteEmpty: false,
          localVersion: 7,
          remoteMaxVersion: 7,
        ),
        SyncDirection.noop,
      );
    });

    test('云端为空时上传本机', () {
      expect(
        decideSyncDirection(
          pendingChanges: false,
          remoteEmpty: true,
          localVersion: 7,
          remoteMaxVersion: 0,
        ),
        SyncDirection.upload,
      );
    });

    test('强制上传绕过落后保护，由显式发布动作直接处理', () {
      expect(
        shouldSkipStaleUpload(
          force: true,
          localVersion: 5,
          remoteMaxVersion: 7,
        ),
        isFalse,
      );
      expect(
        shouldSkipStaleUpload(
          force: false,
          localVersion: 5,
          remoteMaxVersion: 7,
        ),
        isTrue,
      );
    });
  });

  group('WebDAV XML parsing', () {
    test('解析文件列表并跳过目录', () {
      const xml = '''
<?xml version="1.0" encoding="utf-8"?>
<d:multistatus xmlns:d="DAV:">
  <d:response>
    <d:href>/dav/</d:href>
    <d:propstat>
      <d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop>
      <d:status>HTTP/1.1 200 OK</d:status>
    </d:propstat>
  </d:response>
  <d:response>
    <d:href>/dav/1-2.android.masiro</d:href>
    <d:propstat>
      <d:prop>
        <d:resourcetype/>
        <d:getcontentlength>1234</d:getcontentlength>
      </d:prop>
      <d:status>HTTP/1.1 200 OK</d:status>
    </d:propstat>
  </d:response>
</d:multistatus>
''';
      final files = WebDavClient.parseMultistatus(xml);
      expect(files.length, 1);
      expect(files.first.name, '1-2.android.masiro');
      expect(files.first.size, 1234);
    });
  });

  test('发布 latest 阶段有中文文案', () {
    expect(syncTaskPhaseLabel(AppLocalizationsZh(), 'publishing'), '发布最新备份');
  });

  test('快照应用开始前可取消', () async {
    await expectLater(
      SyncSnapshotService().apply(
        <String, dynamic>{},
        enabledCategories: const <SyncCategory>{},
        isCancelled: () => true,
      ),
      throwsA(isA<SyncCanceledException>()),
    );
  });
}

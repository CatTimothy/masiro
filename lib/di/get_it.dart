import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:isar/isar.dart';
import 'package:masiro/data/database/core.dart';
import 'package:masiro/data/database/json/json_store.dart';
import 'package:masiro/data/network/cloudflare_challenge.dart';
import 'package:masiro/di/injectable.dart';
import 'package:masiro/misc/cookie.dart';
import 'package:masiro/misc/log.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/site_user_agent.dart';
import 'package:masiro/misc/url.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

final getIt = GetIt.instance;

Future<void> setupGetIt({bool background = false}) async {
  final watch = Stopwatch()..start();
  // 某些平台（如鸿蒙早期适配）可能拿不到 path_provider 实现：
  // 退回系统临时目录，保证应用还能启动，而不是直接白屏。
  Directory supportDir;
  try {
    supportDir = await getApplicationSupportDirectory();
  } catch (error) {
    supportDir = Directory.systemTemp.createTempSync('masiro');
    // 此时 logger 还没注册，先打印到控制台。
    debugPrint('getApplicationSupportDirectory 失败，改用 ${supportDir.path}: $error');
  }
  final dirMs = watch.elapsedMilliseconds;

  // Register logger, writing to both the console and a daily rotated file
  final logDirectory = Directory(p.join(supportDir.path, 'logs'));
  await logDirectory.create(recursive: true);
  final logStore = LogStore(logDirectory);
  // 注意：必须走 createAppLogger，它固定 ProductionFilter，
  // 否则 release 包里一行日志都不会写。
  final logger = createAppLogger(
    fileOutput: logStore,
    verbose: !kReleaseMode,
  );
  getIt.registerSingleton(logger);
  getIt.registerSingleton(logStore);

  // 必须早于创建 Dio：cf_clearance 只对通过验证时的 UA 有效。
  await initSiteUserAgent(
    background: background,
    onChanged: (userAgent) {
      getIt<Dio>().options.headers[HttpHeaders.userAgentHeader] = userAgent;
    },
  );

  // Register dio
  // 用内存缓存代替 Isar 缓存库：后者会在启动时再打开一个数据库，
  // 强杀后需要 journal 回放，冷启动会卡好几秒。
  final options = CacheOptions(
    store: MemCacheStore(),
    policy: CachePolicy.request,
    hitCacheOnErrorExcept: const [401, 403],
  );
  final dio = Dio(BaseOptions(baseUrl: MasiroUrl.baseUrl))
    ..interceptors.add(DioCacheInterceptor(options: options))
    // Never log headers or bodies: they contain cookies and CSRF tokens.
    ..interceptors.add(
      LogInterceptor(
        requestHeader: false,
        requestBody: false,
        responseHeader: false,
        responseBody: false,
        // 用 info 级别：debug 在 release 下会被过滤，导致日志页几乎空白
        logPrint: (object) => logger.i(object),
      ),
    )
    ..options.headers[HttpHeaders.userAgentHeader] = siteUserAgent
    ..options.followRedirects = false
    ..options.validateStatus =
        (status) => status != null && status >= 200 && status < 400;
  getIt.registerSingleton(dio);
  // 后台 Isolate 无法弹出验证页，只识别、不恢复。
  if (!background) {
    final recovery = CloudflareRecovery(
      loadClearance: loadCloudflareClearance,
      storeClearance: storeCloudflareClearance,
    );
    getIt.registerSingleton(recovery);
    dio.interceptors.add(
      CloudflareChallengeInterceptor(
        dio: dio,
        recovery: recovery,
        log: logger.w,
      ),
    );
  }

  final cacheMs = watch.elapsedMilliseconds;

  // 打印支持目录里的文件名，用来确认 Isar 锁文件到底叫什么。
  try {
    final names = Directory(supportDir.path)
        .listSync()
        .map((e) => p.basename(e.path))
        .join(',');
    logger.i('supportDir files: $names');
  } catch (_) {
    // 忽略
  }

  // 上一次进程被强杀时可能残留锁文件，Isar 会等待约 10 秒才放弃并恢复。
  // 主 Isolate 启动时可以清掉残留锁；后台 Isolate 与主 App 同时存在时
  // 不能删除主 Isolate 持有的锁。
  if (!background) {
    try {
      final entities = Directory(supportDir.path).listSync();
      for (final entity in entities) {
        final path = entity.path;
        final lower = path.toLowerCase();
        // 残锁会让 Isar 等 10 秒；旧版本的 dio_cache.isar 已不再使用，一并清掉。
        if (entity is File &&
            (lower.contains('lock') || lower.contains('dio_cache'))) {
          entity.deleteSync();
        }
      }
    } catch (_) {
      // 清理失败不影响启动
    }
  }

  final isarWatch = Stopwatch()..start();

  // Register storage
  // 鸿蒙没有 Isar 原生库，改用纯 Dart 的 JSON 存储；其它平台保持 Isar。
  if (isOhos) {
    await JsonStore.instance.init(supportDir.path);
    logger.i('OHOS: 使用 JSON 本地存储');
  } else {
    // inspector 只在调试包开启：release 下它会明显拖慢数据库打开速度。
    final isar = await Isar.open(
      dbSchemas,
      directory: supportDir.path,
      inspector: !kReleaseMode,
    );
    getIt.registerSingleton(isar);
  }
  final isarMs = watch.elapsedMilliseconds - cacheMs;
  if (isarWatch.elapsedMilliseconds > 2000) {
    logger.w(
      'Isar.open 耗时 ${isarWatch.elapsedMilliseconds}ms，'
      '通常是上一个进程仍持有锁',
    );
  }

  // 打一下数据库文件大小，便于判断冷启动恢复是否被大库拖慢。
  try {
    final dbFiles = Directory(supportDir.path)
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.isar'))
        .map((f) => '${p.basename(f.path)}=${f.lengthSync() ~/ 1024}KB')
        .join(',');
    logger.i('isar files: $dbFiles');
  } catch (_) {
    // 忽略统计失败
  }

  // Config injectable dependencies
  configureDependencies();

  // Config dio cookie manager。后台 Isolate 使用按账号的显式客户端，
  // 不碰当前账号的 CookieJar。
  if (!background) {
    await resetCookieManager();
  }
  logger.i(
    'setupGetIt: background=$background dir=${dirMs}ms '
    'cache=${cacheMs - dirMs}ms isar=${isarMs}ms '
    'total=${watch.elapsedMilliseconds}ms',
  );
}

import 'dart:async';
import 'dart:io';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/widgets.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/model/failure.dart';
import 'package:masiro/data/repository/notice_notification_service.dart';
import 'package:masiro/data/repository/notice_push_engine.dart';
import 'package:masiro/data/repository/notice_push_store.dart';
import 'package:masiro/data/repository/ohos_background_settings.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/sync/sync_events.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/platform.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 应用消息检查。前台由主 Isolate 轮询；Android 开启后台保活时，
/// 后台由 flutter_background_service 的独立 Isolate 按同一个间隔轮询。
class NoticePushRuntime {
  NoticePushRuntime._();

  static final NoticePushRuntime instance = NoticePushRuntime._();

  static const int _backgroundNotificationId = 4305;

  final NoticePushSettingsStore _settingsStore =
      const NoticePushSettingsStore();
  final NoticePushRuntimeStore _runtimeStore = const NoticePushRuntimeStore();
  final NoticePushEngine _engine = NoticePushEngine();
  Timer? _timer;
  bool _polling = false;
  bool _initialized = false;
  bool _foreground = true;
  bool _backgroundServiceStarted = false;
  NoticePushSettings _settings = const NoticePushSettings();
  StreamSubscription<int>? _syncSubscription;

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    _syncSubscription ??= SyncEvents.instance.applied.listen((_) {
      unawaited(_reloadFromPreferences());
    });
    await NoticeNotificationService.instance.initialize();
    final settings = await _settingsStore.load();
    await apply(settings, startup: true);
    if (isOhos) {
      // 鸿蒙后台保护的开关在设备本地；每次冷启动都交给宿主，保证下次
      // 应用进入后台前宿主已经知道用户启用了哪几种方式。
      final ohosBackground = await const OhosBackgroundSettingsStore().load();
      await NoticeNotificationService.instance.setOhosBackgroundProtection(
        download: ohosBackground.download,
        location: ohosBackground.location,
        pip: ohosBackground.pip,
        notification: ohosBackground.notification,
      );
    }
    _initialized = true;
  }

  Future<void> _reloadFromPreferences() async {
    try {
      final settings = await _settingsStore.load();
      if (settings == _settings) {
        return;
      }
      await apply(settings);
    } catch (error) {
      _log('reload notice settings after sync failed: $error');
    }
  }

  Future<void> apply(
    NoticePushSettings settings, {
    bool startup = false,
  }) async {
    _settings = settings;
    if (Platform.isAndroid && !isOhos) {
      if (settings.backgroundKeepalive) {
        await _configureAndroid(settings);
        await _startAndroidService();
      } else if (!startup) {
        // 冷启动默认关闭保活时不要探测后台服务：部分机型查询服务状态
        // 可能很慢，曾经把首帧启动拖成白屏。
        await _configureAndroid(settings);
        await _stopAndroidService();
      }
    }
    _syncTimerWithLifecycle();
  }

  /// App 前后台状态变化时由根 Widget 调用。
  ///
  /// 前台主 Isolate 负责轮询；后台保活开启时后台 Isolate 负责轮询。
  /// 不开启后台保活时，主 Isolate 的计时器在前后台都尽力运行。
  void setForeground(bool value) {
    _foreground = value;
    if (_initialized) {
      _syncTimerWithLifecycle();
    }
  }

  void _syncTimerWithLifecycle() {
    if (!_initialized) {
      return;
    }
    if (!_settings.enabled || !_settings.anyTypeEnabled) {
      _stopTimer();
      return;
    }
    if (Platform.isAndroid && !isOhos && _settings.backgroundKeepalive) {
      if (_foreground || !_backgroundServiceStarted) {
        _startTimer();
      } else {
        _stopTimer();
      }
      return;
    }
    _startTimer();
  }

  Future<void> _configureAndroid(NoticePushSettings settings) async {
    final l10n = noticePushLocalizations();
    try {
      await FlutterBackgroundService().configure(
        iosConfiguration: IosConfiguration(autoStart: false),
        androidConfiguration: AndroidConfiguration(
          onStart: noticePushBackgroundEntryPoint,
          autoStart: false,
          autoStartOnBoot: settings.backgroundKeepalive,
          isForegroundMode: true,
          foregroundServiceNotificationId: _backgroundNotificationId,
          notificationChannelId: NoticeNotificationService.backgroundChannelId,
          initialNotificationTitle: l10n.noticePushBackgroundTitle,
          initialNotificationContent: l10n.noticePushBackgroundRunning,
          foregroundServiceTypes: const <AndroidForegroundType>[
            AndroidForegroundType.specialUse,
          ],
        ),
      );
    } catch (error) {
      _log('configure background service failed: $error');
    }
  }

  Future<void> _startAndroidService() async {
    final service = FlutterBackgroundService();
    try {
      if (await service.isRunning()) {
        _backgroundServiceStarted = true;
        return;
      }
      _backgroundServiceStarted = await service.startService();
      if (!_backgroundServiceStarted) {
        _log('background service did not start; using main timer fallback');
      }
    } catch (error) {
      _backgroundServiceStarted = false;
      _log('start background service failed: $error');
    }
  }

  Future<void> _stopAndroidService() async {
    try {
      final service = FlutterBackgroundService();
      if (await service.isRunning()) {
        service.invoke('stop');
      }
      _backgroundServiceStarted = false;
    } catch (error) {
      _backgroundServiceStarted = false;
      _log('stop background service failed: $error');
    }
  }

  void _startTimer() {
    _timer ??= Timer.periodic(
      const Duration(minutes: 1),
      (_) => unawaited(_tick()),
    );
    // 回到前台或修改间隔时，若上次检查时间已到则立即补查一次；
    // _tick 内部会按 interval 和时间戳去重。
    unawaited(_tick());
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _tick() async {
    if (_polling) {
      return;
    }
    if (!_settings.enabled || !_settings.anyTypeEnabled) {
      return;
    }
    // 后台保活 Isolate 写过的去重状态和设置必须刷新后再读；
    // 前台和后台使用同一个 interval 与 lastPollAt，互不重复检查。
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final lastPoll = await _runtimeStore.loadLastPollAt();
    final interval = Duration(minutes: _settings.intervalMinutes);
    final now = DateTime.now();
    final effectiveInterval = interval > const Duration(seconds: 1)
        ? interval - const Duration(seconds: 1)
        : interval;
    if (lastPoll != null &&
        now.difference(lastPoll) < effectiveInterval) {
      return;
    }
    // 以开始时间计算下一轮；否则轮询本身耗时会令 1 分钟间隔变成约 2 分钟。
    await _runtimeStore.saveLastPollAt(now);
    _polling = true;
    try {
      final result = await _engine.poll();
      if (!_foreground) {
        await _notifyIfChallenged(result);
      }
      if (result.batches.isNotEmpty) {
        await NoticeNotificationService.instance.showBatches(
          result.batches,
          settings: _settings,
        );
      }
    } catch (error) {
      _log('foreground notice poll failed: $error');
    } finally {
      _polling = false;
    }
  }

  static void _log(String message) {
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().w(message);
    }
  }
}

/// 后台不能弹出验证页，只发通知提醒用户打开应用。
Future<void> _notifyIfChallenged(NoticePushPollResult result) async {
  final error = result.error;
  if (error != null &&
      toFailure(error).type == FailureType.cloudflareChallenge) {
    await NoticeNotificationService.instance.showCloudflareNotice();
  }
}

/// Android 常驻后台 Isolate 的入口。每次整分钟检查一次，按设置里的周期决定
/// 是否真正请求站点；开启前台保活后可在 App 被划掉时继续工作。
@pragma('vm:entry-point')
Future<void> noticePushBackgroundEntryPoint(ServiceInstance service) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  try {
    await setupGetIt(background: true);
    await PreferencesRepository.init();
    await NoticeNotificationService.instance.initialize(background: true);
  } catch (error) {
    await service.stopSelf();
    return;
  }
  const settingsStore = NoticePushSettingsStore();
  final engine = NoticePushEngine();
  var polling = false;
  var stopped = false;
  const runtimeStore = NoticePushRuntimeStore();

  service.on('stop').listen((_) async {
    stopped = true;
    await service.stopSelf();
  });

  Timer.periodic(const Duration(minutes: 1), (_) async {
    if (stopped || polling) {
      return;
    }
    try {
      // 后台 Isolate 的 SharedPreferences 是独立缓存；不 reload 会读不到
      // 主 Isolate 刚修改的检查间隔、前台标志和消息去重状态。
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final settings = await settingsStore.load();
      if (!settings.backgroundKeepalive) {
        stopped = true;
        await service.stopSelf();
        return;
      }
      if (!settings.enabled || !settings.anyTypeEnabled) {
        return;
      }
      if (prefs.getBool(NoticePushRuntimeFlag.appForegroundKey) ?? false) {
        return;
      }
      final lastPoll = await runtimeStore.loadLastPollAt();
      final now = DateTime.now();
      final interval = Duration(minutes: settings.intervalMinutes);
      final effectiveInterval = interval > const Duration(seconds: 1)
          ? interval - const Duration(seconds: 1)
          : interval;
      if (lastPoll != null &&
          now.difference(lastPoll) < effectiveInterval) {
        return;
      }
      await runtimeStore.saveLastPollAt(now);
      polling = true;
      try {
        final result = await engine.poll();
        await _notifyIfChallenged(result);
        if (result.batches.isNotEmpty) {
          await NoticeNotificationService.instance.showBatches(
            result.batches,
            settings: settings,
          );
        }
      } finally {
        polling = false;
      }
    } catch (error) {
      if (getIt.isRegistered<Logger>()) {
        getIt<Logger>().w('background notice poll failed: $error');
      }
    }
  });
}

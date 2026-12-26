import 'dart:async';
import 'dart:io';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/widgets.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/notice_notification_service.dart';
import 'package:masiro/data/repository/notice_push_engine.dart';
import 'package:masiro/data/repository/notice_push_store.dart';
import 'package:masiro/data/repository/ohos_background_settings.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/sync/sync_events.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/platform.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 应用前台时的消息检查（桌面/iOS/Android 未开后台保活时的兜底）。
/// Android 开了后台保活时由 flutter_background_service 的独立 Isolate 接管。
class NoticePushRuntime {
  NoticePushRuntime._();

  static final NoticePushRuntime instance = NoticePushRuntime._();

  static const int _backgroundNotificationId = 4305;

  final NoticePushSettingsStore _settingsStore =
      const NoticePushSettingsStore();
  final NoticePushEngine _engine = NoticePushEngine();
  Timer? _timer;
  DateTime? _lastPoll;
  bool _polling = false;
  bool _initialized = false;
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
        _stopTimer();
        await _startAndroidService();
      } else if (startup) {
        // 冷启动默认关闭保活时不要探测后台服务：部分机型查询服务状态
        // 可能很慢，曾经把首帧启动拖成白屏。
        if (settings.enabled) {
          _startTimer();
        } else {
          _stopTimer();
        }
      } else {
        await _configureAndroid(settings);
        await _stopAndroidService();
        if (settings.enabled) {
          _startTimer();
        } else {
          _stopTimer();
        }
      }
    } else if (settings.enabled) {
      _startTimer();
    } else {
      _stopTimer();
    }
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
        return;
      }
      final started = await service.startService();
      if (!started && _settings.enabled) {
        _startTimer();
      }
    } catch (error) {
      _log('start background service failed: $error');
      if (_settings.enabled) {
        _startTimer();
      }
    }
  }

  Future<void> _stopAndroidService() async {
    try {
      final service = FlutterBackgroundService();
      if (await service.isRunning()) {
        service.invoke('stop');
      }
    } catch (error) {
      _log('stop background service failed: $error');
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _lastPoll = DateTime.now().subtract(const Duration(days: 1));
    _timer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => unawaited(_tick()),
    );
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
    // Android 前台由应用内页面负责；iOS 没有后台刷新保障，前台定时轮询
    // 至少能作为尽力而为的本地通知路径。
    if (Platform.isAndroid && !isOhos) {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(NoticePushRuntimeFlag.appForegroundKey) ?? false) {
        return;
      }
    }
    final interval = Duration(minutes: _settings.intervalMinutes);
    final now = DateTime.now();
    final effectiveInterval = interval > const Duration(seconds: 1)
        ? interval - const Duration(seconds: 1)
        : interval;
    if (_lastPoll != null &&
        now.difference(_lastPoll!) < effectiveInterval) {
      return;
    }
    // 以开始时间计算下一轮；否则轮询本身耗时会令 1 分钟间隔变成约 2 分钟。
    _lastPoll = now;
    _polling = true;
    try {
      final result = await _engine.poll();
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
  var lastPoll = DateTime.now().subtract(const Duration(days: 1));

  service.on('stop').listen((_) async {
    stopped = true;
    await service.stopSelf();
  });

  Timer.periodic(const Duration(minutes: 1), (_) async {
    if (stopped || polling) {
      return;
    }
    try {
      final settings = await settingsStore.load();
      if (!settings.backgroundKeepalive) {
        stopped = true;
        await service.stopSelf();
        return;
      }
      if (!settings.enabled || !settings.anyTypeEnabled) {
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(NoticePushRuntimeFlag.appForegroundKey) ?? false) {
        return;
      }
      final now = DateTime.now();
      final interval = Duration(minutes: settings.intervalMinutes);
      final effectiveInterval = interval > const Duration(seconds: 1)
          ? interval - const Duration(seconds: 1)
          : interval;
      if (now.difference(lastPoll) < effectiveInterval) {
        return;
      }
      lastPoll = now;
      polling = true;
      try {
        final result = await engine.poll();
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

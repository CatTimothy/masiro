import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_desktop_notifications/flutter_desktop_notifications.dart';
import 'package:masiro/misc/app_target.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/tray_icon.dart';
import 'package:masiro/tts/tts_log.dart';

/// 桌面原生通知：WebDAV 同步、离线下载。
///
/// 只在 Windows/macOS/Linux 上生效。点击通知后先恢复窗口，再交由路由模块
/// 跳转；Linux/macOS 的任务本身只会在应用进程存活时运行。
class DesktopNotificationService {
  DesktopNotificationService._();

  static final DesktopNotificationService instance =
      DesktopNotificationService._();

  static const _groupId = 'masiro';
  static const _syncId = 'masiro_sync';
  static const _downloadId = 'masiro_download';
  static const _ttsId = 'masiro_tts';
  static const _ttsMirrorId = 'masiro_tts_mirror';
  static const MethodChannel _windowsTtsCardChannel =
      MethodChannel('com.qingnovel.masiro/tts_card');
  static const MethodChannel _windowsNotificationChannel =
      MethodChannel('windows_notification');

  DesktopNotifier? _notifier;
  bool _windowsTtsCardReady = false;
  bool _windowsTtsMirrorShown = false;
  Future<void>? _initFuture;

  Timer? _syncTimer;
  bool _syncActive = false;
  bool _syncShown = false;
  String _syncBody = 'WebDAV 同步中';

  String? _lastDownloadText;
  int? _lastDownloadPercent;
  String? _lastTtsSignature;

  /// 由 deep_link_handler 在应用启动后接入，避免桌面通知服务反向依赖路由。
  Future<void> Function(String? target)? onOpenTarget;

  /// 由 TTS 模块注入；通知按钮触发 tts:xxx 时无需依赖路由。
  Future<void> Function(String command)? onTtsCommand;

  /// TTS 按钮点击后立即重发通知，避免 Windows 把 Toast 从消息区移除。
  Future<void> Function()? onTtsRefresh;

  String get _appId {
    const base = 'com.qingnovel.masiro';
    return kDebugMode ? '$base.debug' : base;
  }

  Future<void> _ensureWindowsTtsCard() async {
    if (Platform.isWindows == false || _windowsTtsCardReady) return;
    _windowsTtsCardReady = true;
    _windowsTtsCardChannel.setMethodCallHandler((call) async {
      if (call.method != 'command') return null;
      final command = call.arguments as String?;
      if (command == null || command.isEmpty) return null;
      await onTtsCommand?.call(command);
      return null;
    });
  }

  Future<void> _ensureInitialized() {
    if (!isDesktop || isOhos) {
      return Future<void>.value();
    }
    _initFuture ??= _initialize();
    return _initFuture!;
  }

  Future<void> _initialize() async {
    try {
      if (Platform.isWindows) {
        await WindowsNotification.registerAumid(
          aumid: _appId,
          displayName: '真白萌',
        );
      }
      final notifier = DesktopNotifier(
        appName: '真白萌',
        appId: _appId,
      );
      final granted = await notifier.requestPermission();
      if (!granted) {
        return;
      }
      await notifier.setCallback((details) {
        if (details.event == NotificationEvent.activated) {
          final target = details.arguments ?? details.message.launch;
          final ttsCommand = onTtsCommand;
          if (target != null &&
              target.startsWith('tts:') &&
              ttsCommand != null) {
            unawaited(() async {
              await ttsCommand(target.substring(4));
              await onTtsRefresh?.call();
            }());
            return;
          }
          unawaited(_onActivated(target));
        }
      });
      _notifier = notifier;
    } catch (error) {
      debugPrint('desktop notification init failed: $error');
    }
  }

  /// 同步开始时只设置 2 秒延迟；短任务不会弹出系统通知，避免实时同步刷屏。
  Future<void> startSync() async {
    if (!isDesktop || isOhos) {
      return;
    }
    _syncActive = true;
    _syncShown = false;
    _syncBody = 'WebDAV 同步中';
    _syncTimer?.cancel();
    _syncTimer = Timer(const Duration(seconds: 2), () {
      if (_syncActive) {
        unawaited(_showSyncNow());
      }
    });
  }

  Future<void> updateSyncDirection(String direction) async {
    if (!isDesktop || isOhos) {
      return;
    }
    _syncBody = switch (direction) {
      'upload' => 'WebDAV 同步中：上传',
      'download' => 'WebDAV 同步中：下载',
      _ => 'WebDAV 同步中',
    };
    if (_syncShown) {
      await _showSyncNow();
    }
  }

  Future<void> stopSync() async {
    _syncActive = false;
    _syncTimer?.cancel();
    _syncTimer = null;
    _syncShown = false;
    _syncBody = 'WebDAV 同步中';
    if (isDesktop && !isOhos) {
      await _cancel(_syncId);
    }
  }

  Future<void> _showSyncNow() async {
    if (!_syncActive) {
      return;
    }
    await _ensureInitialized();
    final notifier = _notifier;
    if (notifier == null || !_syncActive) {
      return;
    }
    try {
      await notifier.show(
        NotificationMessage.fromPluginTemplate(
          _syncId,
          'WebDAV 同步',
          _syncBody,
          launch: AppTarget.syncTasks,
          group: _groupId,
          audio: const NotificationAudio.silent(),
        ),
      );
      _syncShown = true;
    } catch (error) {
      debugPrint('desktop sync notification failed: $error');
    }
  }

  /// 消息推送系统通知。ID 按账号/类型区分，后到的同类型消息会替换旧通知。
  Future<bool> showNotice({
    required String id,
    required String title,
    required String body,
    required String launch,
  }) async {
    if (!isDesktop || isOhos) {
      return false;
    }
    await _ensureInitialized();
    final notifier = _notifier;
    if (notifier == null) {
      return false;
    }
    try {
      await notifier.show(
        NotificationMessage.fromPluginTemplate(
          id,
          title,
          body,
          launch: launch,
          group: _groupId,
        ),
      );
      return true;
    } catch (error) {
      debugPrint('desktop notice notification failed: $error');
      return false;
    }
  }

  /// Windows 系统通知卡片：沿用测试通知完全相同的
  /// flutter_desktop_notifications 通道，不用 SMTC 作为唯一入口。
  Future<void> showTts({
    required String title,
    required String chapter,
    required double rate,
    required bool playing,
    bool force = false,
  }) async {
    if (!isDesktop || isOhos) {
      return;
    }
    final rateText = '${rate.toStringAsFixed(1)}×';
    final body = chapter.isEmpty ? rateText : '$chapter · $rateText';
    final signature = '$title|$chapter|${rate.toStringAsFixed(1)}|$playing';
    if (!force && signature == _lastTtsSignature) return;
    if (Platform.isWindows) {
      await _ensureWindowsTtsCard();
      try {
        await _windowsTtsCardChannel.invokeMethod<void>('show', <String, Object>{
          'title': title.isEmpty ? '真白萌听书' : title,
          'chapter': chapter,
          'rate': rate,
          'playing': playing,
        });
        await _showWindowsTtsMirror(
          title: title.isEmpty ? '真白萌听书' : title,
          chapter: chapter,
          rate: rate,
          playing: playing,
        );
        _lastTtsSignature = signature;
        TtsLog.i('windows tts card: shown title=$title playing=$playing');
      } catch (error) {
        TtsLog.e('windows tts card failed', error: error);
      }
      return;
    }
    await _ensureInitialized();
    final notifier = _notifier;
    if (notifier == null) {
      TtsLog.i('desktop tts notification: notifier unavailable');
      return;
    }
    try {
      await notifier.show(
        NotificationMessage.fromPluginTemplate(
          _ttsId,
          title.isEmpty ? '真白萌听书' : title,
          body,
          launch: 'masiro://tts/resume',
          group: _groupId,
          scenario: NotificationScenario.reminder,
          duration: NotificationDuration.long,
          audio: const NotificationAudio.silent(),
          actions: <NotificationAction>[
            NotificationAction(
              content: playing ? '暂停' : '播放',
              arguments: 'tts:toggle',
            ),
            const NotificationAction(
              content: '减速',
              arguments: 'tts:speedDown',
            ),
            const NotificationAction(
              content: '加速',
              arguments: 'tts:speedUp',
            ),
            const NotificationAction(
              content: '停止',
              arguments: 'tts:stop',
            ),
          ],
        ),
      );
      _lastTtsSignature = signature;
      TtsLog.i('desktop tts notification: shown title=$title playing=$playing');
    } catch (error) {
      TtsLog.e('desktop tts notification failed', error: error);
    }
  }

  Future<void> hideTts() async {
    _lastTtsSignature = null;
    if (!isDesktop || isOhos) return;
    if (Platform.isWindows) {
      await _ensureWindowsTtsCard();
      try {
        await _windowsTtsCardChannel.invokeMethod<void>('hide');
      } catch (error) {
        TtsLog.e('windows tts card hide failed', error: error);
      }
      await _hideWindowsTtsMirror();
      return;
    }
    TtsLog.i('desktop tts notification: hide');
    await _cancel(_ttsId);
  }

  Future<void> showDownload(String text, int percent) async {
    if (!isDesktop || isOhos) {
      return;
    }
    final safePercent = percent.clamp(0, 100).toInt();
    if (_lastDownloadText == text && _lastDownloadPercent == safePercent) {
      return;
    }
    await _ensureInitialized();
    final notifier = _notifier;
    if (notifier == null) {
      return;
    }
    try {
      await notifier.show(
        NotificationMessage.fromPluginTemplate(
          _downloadId,
          '离线下载',
          text,
          launch: AppTarget.downloads,
          group: _groupId,
          audio: const NotificationAudio.silent(),
          progress: NotificationProgress(
            value: safePercent / 100.0,
            status: text,
          ),
        ),
      );
      _lastDownloadText = text;
      _lastDownloadPercent = safePercent;
    } catch (error) {
      debugPrint('desktop download notification failed: $error');
    }
  }

  Future<void> hideDownload() async {
    _lastDownloadText = null;
    _lastDownloadPercent = null;
    if (isDesktop && !isOhos) {
      await _cancel(_downloadId);
    }
  }

  Future<void> _showWindowsTtsMirror({
    required String title,
    required String chapter,
    required double rate,
    required bool playing,
  }) async {
    await _ensureInitialized();
    final notifier = _notifier;
    if (notifier == null) return;
    final rateText = '${rate.toStringAsFixed(1)}×';
    final stateText = playing ? '播放中' : '已暂停';
    final body = chapter.isEmpty
        ? '$rateText · $stateText'
        : '$chapter · $rateText · $stateText';
    try {
      // 原生 Windows 通知支持 suppress_popup：只进通知中心，不弹系统卡片，
      // 避免盖住右下角自己的 TTS 常驻浮窗。
      final xml = '<toast scenario="reminder" duration="long">'
          '<visual><binding template="ToastGeneric">'
          '<text>${_xmlEscape(title)}</text>'
          '<text>${_xmlEscape(body)}</text>'
          '</binding></visual><audio silent="true"/></toast>';
      await _windowsNotificationChannel.invokeMethod<void>('show_toast', {
        'tag': _ttsMirrorId,
        'template': xml,
        'payload': jsonEncode({
          'title': title,
          'body': body,
          'tag': _ttsMirrorId,
          'templateType': 'plugin',
          'payload': const <String, Object?>{},
          'group': _groupId,
          'launch': 'masiro://tts/resume',
        }),
        'group': _groupId,
        'launch': 'masiro://tts/resume',
        'application_id': _appId,
        'suppress_popup': true,
      });
      _windowsTtsMirrorShown = true;
    } catch (error) {
      TtsLog.e('windows tts mirror failed', error: error);
    }
  }

  Future<void> _hideWindowsTtsMirror() async {
    if (!_windowsTtsMirrorShown) return;
    _windowsTtsMirrorShown = false;
    await _cancel(_ttsMirrorId);
  }

  static String _xmlEscape(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  Future<void> _cancel(String id) async {
    final notifier = _notifier;
    if (notifier == null) {
      return;
    }
    try {
      await notifier.cancel(id, group: _groupId);
    } catch (error) {
      debugPrint('desktop notification cancel failed: $error');
    }
  }

  Future<void> _onActivated(String? target) async {
    if (!isDesktop || isOhos) {
      return;
    }
    if (Platform.isWindows) {
      try {
        await WindowsNotification.bringAppToForeground();
      } catch (_) {
        // 窗口恢复失败不影响后续路由；showDesktopWindow 再兜底一次。
      }
    }
    try {
      await showDesktopWindow();
    } catch (_) {
      // 某些桌面环境不允许自动聚焦时忽略。
    }
    final handler = onOpenTarget;
    if (handler != null) {
      await handler(target);
    }
  }
}

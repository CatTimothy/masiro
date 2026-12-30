import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/model/notice_center.dart';
import 'package:masiro/data/repository/notice_push_engine.dart';
import 'package:masiro/data/repository/notice_push_store.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/desktop_notification_service.dart';
import 'package:masiro/misc/platform.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 发送系统通知：Android/iOS 走 flutter_local_notifications，桌面走现有的
/// DesktopNotificationService。点击通知时只把 payload 交给上层路由。
class NoticeNotificationService {
  NoticeNotificationService._();

  static final NoticeNotificationService instance =
      NoticeNotificationService._();

  static const String backgroundChannelId = 'masiro_notice_background';
  static const String _novelChannelId = 'masiro_notice_novel';
  static const String _systemChannelId = 'masiro_notice_system';
  static const String _replyChannelId = 'masiro_notice_reply';
  static const String _testNotificationId = 'masiro_notice_test';
  static const int _testNotificationIntId = 4306;
  static const int _cloudflareNotificationIntId = 4307;
  static const String _cloudflareNoticeAtKey = 'cloudflare_notice_at';
  static const Duration _cloudflareNoticeInterval = Duration(hours: 12);
  static const MethodChannel _ohosChannel = MethodChannel(
    'com.qingnovel.masiro/notifications',
  );

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  Future<void>? _initFuture;
  bool _initialized = false;
  Future<void> Function(Map<String, dynamic> payload)? _payloadHandler;
  Map<String, dynamic>? _pendingPayload;

  // FNI 只覆盖 Android/iOS；鸿蒙走原生通知通道。
  bool get _fniSupported =>
      !isDesktop && !isOhos && (Platform.isAndroid || Platform.isIOS);

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _fniSupported
          ? _plugin.resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
          : null;

  IOSFlutterLocalNotificationsPlugin? get _ios =>
      _fniSupported
          ? _plugin
              .resolvePlatformSpecificImplementation<
                  IOSFlutterLocalNotificationsPlugin
              >()
          : null;

  void setPayloadHandler(
    Future<void> Function(Map<String, dynamic> payload) handler,
  ) {
    _payloadHandler = handler;
    final pending = _pendingPayload;
    _pendingPayload = null;
    if (pending != null) {
      unawaited(handler(pending));
    }
  }

  Future<void> initialize({bool background = false}) {
    _initFuture ??= _initialize(background: background);
    return _initFuture!;
  }

  Future<void> _initialize({required bool background}) async {
    if (_initialized) {
      return;
    }
    if (!_fniSupported) {
      _initialized = true;
      return;
    }
    // FNI 的 defaultIcon 传资源名（不是 @drawable/...）；传错会在 runApp
    // 之前抛 PlatformException，表现为启动白屏。
    const android = AndroidInitializationSettings('ic_stat_notice');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _plugin.initialize(
      const InitializationSettings(android: android, iOS: ios),
      onDidReceiveNotificationResponse: (response) {
        unawaited(handlePayload(response.payload));
      },
    );
    if (Platform.isAndroid) {
      await _createAndroidChannels(noticePushLocalizations());
    }
    _initialized = true;
  }

  /// 在主 Isolate 启动、并且路由器已经创建后调用，处理“点通知冷启动”。
  Future<void> bindLaunchPayload() async {
    if (!_fniSupported) {
      return;
    }
    await initialize();
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp != true) {
        return;
      }
      final payload = details?.notificationResponse?.payload;
      if (payload != null && payload.isNotEmpty) {
        await handlePayload(payload);
      }
    } catch (error) {
      _log('bindLaunchPayload failed: $error');
    }
  }

  Future<void> _createAndroidChannels(AppLocalizations l10n) async {
    final android = _android;
    if (android == null) {
      return;
    }
    Future<void> create(
      String id,
      String name,
      String description, {
      required Importance importance,
      bool showBadge = false,
    }) {
      return android.createNotificationChannel(
        AndroidNotificationChannel(
          id,
          name,
          description: description,
          importance: importance,
          showBadge: showBadge,
        ),
      );
    }

    final description = l10n.noticePushChannelDesc;
    await create(
      _novelChannelId,
      l10n.noticePushChannelNovel,
      description,
      importance: Importance.high,
      showBadge: true,
    );
    await create(
      _systemChannelId,
      l10n.noticePushChannelSystem,
      description,
      importance: Importance.high,
      showBadge: true,
    );
    await create(
      _replyChannelId,
      l10n.noticePushChannelReply,
      description,
      importance: Importance.high,
      showBadge: true,
    );
    await create(
      backgroundChannelId,
      l10n.noticePushChannelBackground,
      l10n.noticePushChannelBackgroundDesc,
      importance: Importance.low,
    );
  }

  String _channelId(NoticeTab tab) {
    return switch (tab) {
      NoticeTab.novelUpdate => _novelChannelId,
      NoticeTab.system => _systemChannelId,
      NoticeTab.reply => _replyChannelId,
    };
  }

  String _channelName(NoticeTab tab, AppLocalizations l10n) {
    return switch (tab) {
      NoticeTab.novelUpdate => l10n.noticePushChannelNovel,
      NoticeTab.system => l10n.noticePushChannelSystem,
      NoticeTab.reply => l10n.noticePushChannelReply,
    };
  }

  String _typeLabel(NoticeTab tab, AppLocalizations l10n) {
    return switch (tab) {
      NoticeTab.novelUpdate => l10n.noticePushNovelUpdate,
      NoticeTab.system => l10n.noticePushSystem,
      NoticeTab.reply => l10n.noticePushReply,
    };
  }

  Future<bool> notificationsEnabled() async {
    if (isDesktop) {
      return true;
    }
    if (isOhos) {
      try {
        return await _ohosChannel.invokeMethod<bool>(
              'areNotificationsEnabled',
            ) ??
            false;
      } catch (error) {
        _log('query Harmony notification permission failed: $error');
        return false;
      }
    }
    if (!_fniSupported) {
      return false;
    }
    await initialize();
    if (Platform.isAndroid) {
      return await _android?.areNotificationsEnabled() ?? false;
    }
    final options = await _ios?.checkPermissions();
    return (options?.isEnabled ?? false) ||
        (options?.isProvisionalEnabled ?? false);
  }

  Future<bool> requestNotificationPermission() async {
    if (isDesktop) {
      return true;
    }
    if (isOhos) {
      try {
        return await _ohosChannel.invokeMethod<bool>(
              'requestNotificationPermission',
            ) ??
            false;
      } catch (error) {
        _log('request Harmony notification permission failed: $error');
        return false;
      }
    }
    if (!_fniSupported) {
      return false;
    }
    await initialize();
    if (Platform.isAndroid) {
      return await _android?.requestNotificationsPermission() ?? false;
    }
    return await _ios?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        ) ??
        false;
  }

  Future<void> openSystemNotificationSettings() async {
    await openAppSettings();
  }

  /// 把鸿蒙后台保护的四个开关交给宿主。宿主在应用进入后台时才开始
  /// 长时任务/画中画/常驻通知，进入前台时自动收起。
  Future<void> setOhosBackgroundProtection({
    required bool download,
    required bool location,
    required bool pip,
    required bool notification,
  }) async {
    if (!isOhos) {
      return;
    }
    try {
      await _ohosChannel.invokeMethod<bool>('setBackgroundProtection', {
        'download': download,
        'location': location,
        'pip': pip,
        'notification': notification,
      });
    } catch (error) {
      _log('set Harmony background protection failed: $error');
    }
  }

  Future<bool> requestOhosBackgroundLocationPermission() async {
    if (!isOhos) {
      return false;
    }
    try {
      return await _ohosChannel.invokeMethod<bool>(
            'requestBackgroundLocationPermission',
          ) ??
          false;
    } catch (error) {
      _log('request Harmony background location permission failed: $error');
      return false;
    }
  }

  Future<bool> isIgnoringBatteryOptimizations() async {
    if (!Platform.isAndroid) {
      return false;
    }
    return Permission.ignoreBatteryOptimizations.isGranted;
  }

  Future<bool> requestIgnoreBatteryOptimizations() async {
    if (!Platform.isAndroid) {
      return false;
    }
    final status = await Permission.ignoreBatteryOptimizations.request();
    return status.isGranted;
  }

  Future<bool> showTestNotification() async {
    final l10n = noticePushLocalizations();
    final testPayload = jsonEncode(<String, dynamic>{
      'v': 1,
      'openNoticeCenter': true,
    });
    if (isDesktop) {
      try {
        return await DesktopNotificationService.instance.showNotice(
          id: _testNotificationId,
          title: l10n.noticePushTestTitle,
          body: l10n.noticePushTestBody,
          launch: _targetFor(testPayload),
        );
      } catch (error) {
        _log('desktop test notification failed: $error');
        return false;
      }
    }
    if (isOhos) {
      if (!await notificationsEnabled() &&
          !await requestNotificationPermission()) {
        return false;
      }
      try {
        final route = _targetFor(testPayload);
        return await _ohosChannel.invokeMethod<bool>(
              'showNotification',
              <String, dynamic>{
                'id': _testNotificationIntId,
                'title': l10n.noticePushTestTitle,
                'body': l10n.noticePushTestBody,
                'route': route,
              },
            ) ??
            false;
      } catch (error) {
        _log('Harmony test notification failed: $error');
        return false;
      }
    }
    if (!_fniSupported) {
      return false;
    }
    await initialize();
    if (!await notificationsEnabled() &&
        !await requestNotificationPermission()) {
      return false;
    }
    try {
      await _plugin.show(
        _testNotificationIntId,
        l10n.noticePushTestTitle,
        l10n.noticePushTestBody,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _novelChannelId,
            l10n.noticePushChannelNovel,
            channelDescription: l10n.noticePushChannelDesc,
            importance: Importance.high,
            priority: Priority.high,
            styleInformation: BigTextStyleInformation(l10n.noticePushTestBody),
            visibility: NotificationVisibility.private,
            category: AndroidNotificationCategory.message,
          ),
          iOS: const DarwinNotificationDetails(
            threadIdentifier: _testNotificationId,
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
        payload: testPayload,
      );
      return true;
    } catch (error) {
      _log('test notification failed: $error');
      return false;
    }
  }

  /// 后台检查被 Cloudflare 拦截时提醒用户打开应用完成验证。
  Future<void> showCloudflareNotice() async {
    if (!Platform.isAndroid) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    final last = prefs.getInt(_cloudflareNoticeAtKey) ?? 0;
    if (now - last < _cloudflareNoticeInterval.inMilliseconds) {
      return;
    }
    final l10n = noticePushLocalizations();
    try {
      await _plugin.show(
        _cloudflareNotificationIntId,
        l10n.cloudflareVerifyTitle,
        l10n.cloudflareNoticeBody,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _systemChannelId,
            l10n.noticePushChannelSystem,
            channelDescription: l10n.noticePushChannelDesc,
          ),
        ),
      );
      await prefs.setInt(_cloudflareNoticeAtKey, now);
    } catch (error) {
      _log('cloudflare notification failed: $error');
    }
  }

  /// 展示一批消息。每个账号、每个类型只保留一条系统通知。
  Future<void> showBatches(
    List<NoticePushBatch> batches, {
    required NoticePushSettings settings,
  }) async {
    if (batches.isEmpty) {
      return;
    }
    if (isDesktop) {
      for (final batch in batches) {
        await _showDesktop(batch, settings);
      }
      return;
    }
    if (isOhos) {
      final l10n = noticePushLocalizations();
      for (final batch in batches) {
        if (batch.events.isEmpty) {
          continue;
        }
        final description = _buildNotificationText(batch, settings, l10n);
        final payload = _payload(batch);
        try {
          await _ohosChannel.invokeMethod<bool>(
            'showNotification',
            <String, dynamic>{
              'id': _notificationId(batch.accountId, batch.tab),
              'title': description.title,
              'body': description.body,
              'route': _targetFor(payload),
            },
          );
        } catch (error) {
          _log('Harmony message notification failed: $error');
        }
      }
      return;
    }
    if (!_fniSupported) {
      return;
    }
    await initialize();
    final l10n = noticePushLocalizations();
    for (final batch in batches) {
      if (batch.events.isEmpty) {
        continue;
      }
      final description = _buildNotificationText(batch, settings, l10n);
      final payload = _payload(batch);
      await _plugin.show(
        _notificationId(batch.accountId, batch.tab),
        description.title,
        description.body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId(batch.tab),
            _channelName(batch.tab, l10n),
            channelDescription: l10n.noticePushChannelDesc,
            importance: Importance.high,
            priority: Priority.high,
            styleInformation: BigTextStyleInformation(
              description.bigText,
              contentTitle: description.title,
            ),
            visibility: NotificationVisibility.private,
            category: AndroidNotificationCategory.message,
            autoCancel: true,
          ),
          iOS: DarwinNotificationDetails(
            threadIdentifier: 'masiro_notice_${batch.tab.name}',
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
        payload: payload,
      );
    }
  }

  Future<void> _showDesktop(
    NoticePushBatch batch,
    NoticePushSettings settings,
  ) async {
    final l10n = noticePushLocalizations();
    final description = _buildNotificationText(batch, settings, l10n);
    final payload = _payload(batch);
    final target = _targetFor(payload);
    await DesktopNotificationService.instance.showNotice(
      id: 'masiro_notice_${batch.accountId}_${batch.tab.name}',
      title: description.title,
      body: description.body,
      launch: target,
    );
  }

  _NoticeText _buildNotificationText(
    NoticePushBatch batch,
    NoticePushSettings settings,
    AppLocalizations l10n,
  ) {
    final events = batch.events;
    final count = events.length;
    final typeLabel = _typeLabel(batch.tab, l10n);
    var title = count > 1
        ? l10n.noticePushBatchTitle(typeLabel, count)
        : typeLabel;
    if (settings.allAccounts) {
      final name = batch.accountName.trim();
      title = '$title · ${name.isEmpty ? '#${batch.accountId}' : name}';
    }
    final summary = l10n.noticePushNewMessages(count);
    final body = settings.hideContent
        ? summary
        : _eventBody(events.first, batch.tab, l10n);
    final lines = <String>[
      for (final event in events.take(5))
        settings.hideContent
            ? summary
            : _eventBody(event, batch.tab, l10n),
    ];
    final bigText = settings.hideContent
        ? summary
        : count > 1
            ? lines.join('\n')
            : body;
    return _NoticeText(title: title, body: body, bigText: bigText);
  }

  String _eventBody(
    NoticePushEvent event,
    NoticeTab tab,
    AppLocalizations l10n,
  ) {
    final content = event.content.trim();
    if (content.isNotEmpty) {
      if (tab == NoticeTab.reply && event.userName.trim().isNotEmpty) {
        return l10n.noticePushReplyBody(
          event.userName.trim(),
          _truncate(content, 280),
        );
      }
      return _truncate(content, 300);
    }
    final title = event.title.trim();
    if (title.isNotEmpty) {
      return title;
    }
    return _typeLabel(tab, l10n);
  }

  String _payload(NoticePushBatch batch) {
    final events = batch.events;
    final map = <String, dynamic>{
      'v': 1,
      'accountId': batch.accountId,
      'accountName': batch.accountName,
      'tab': batch.tab.name,
      'single': events.length == 1,
    };
    if (events.length == 1) {
      final event = events.first;
      map['event'] = <String, dynamic>{
        'itemId': event.itemId,
        'title': event.title,
        'noticeId': event.noticeId,
        'targetUrl': event.targetUrl,
        'novelId': event.novelId,
        'chapterId': event.chapterId,
      };
    }
    return jsonEncode(map);
  }

  Future<void> handlePayload(String? raw) async {
    if (raw == null || raw.isEmpty) {
      return;
    }
    Map<String, dynamic>? payload;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        payload = Map<String, dynamic>.from(decoded);
      }
    } catch (error) {
      _log('invalid notification payload: $error');
      return;
    }
    if (payload == null) {
      return;
    }
    final handler = _payloadHandler;
    if (handler == null) {
      _pendingPayload = payload;
      return;
    }
    try {
      await handler(payload);
    } catch (error) {
      _log('handle notification payload failed: $error');
    }
  }

  String _targetFor(String payload) {
    return Uri(
      scheme: 'masiro',
      host: 'notice',
      queryParameters: <String, String>{'payload': payload},
    ).toString();
  }

  int _notificationId(int accountId, NoticeTab tab) {
    return 0x40000000 +
        ((accountId * 31 + tab.index) & 0x0fffffff);
  }

  static String _truncate(String value, int maxLength) {
    if (value.length <= maxLength) {
      return value;
    }
    return '${value.substring(0, maxLength)}…';
  }

  static void _log(String message) {
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().w(message);
    }
  }
}

class _NoticeText {
  const _NoticeText({
    required this.title,
    required this.body,
    required this.bigText,
  });

  final String title;
  final String body;
  final String bigText;
}

/// 供后台 Isolate 和设置页复用，避免依赖 BuildContext。
AppLocalizations noticePushLocalizations() {
  final locale = PlatformDispatcher.instance.locale;
  try {
    return lookupAppLocalizations(locale);
  } catch (_) {
    return lookupAppLocalizations(const Locale('zh'));
  }
}

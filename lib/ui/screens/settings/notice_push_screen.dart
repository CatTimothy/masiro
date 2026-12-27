import 'dart:io';

import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/notice_center.dart';
import 'package:masiro/data/repository/notice_notification_service.dart';
import 'package:masiro/data/repository/notice_push_runtime.dart';
import 'package:masiro/data/repository/notice_push_store.dart';
import 'package:masiro/data/repository/ohos_background_settings.dart';
import 'package:masiro/misc/choice_dialog.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

/// 消息推送、系统通知权限、后台保活与自启动引导。
class NoticePushScreen extends StatefulWidget {
  const NoticePushScreen({super.key});

  @override
  State<NoticePushScreen> createState() => _NoticePushScreenState();
}

class _NoticePushScreenState extends State<NoticePushScreen> {
  static const _store = NoticePushSettingsStore();
  static const _ohosBackgroundStore = OhosBackgroundSettingsStore();

  NoticePushSettings _settings = const NoticePushSettings();
  OhosBackgroundSettings _ohosBackground = const OhosBackgroundSettings();
  bool _loading = true;
  Future<void> _saveQueue = Future<void>.value();
  bool _notificationGranted = false;
  bool _batteryIgnored = false;

  bool get _localMobile => !isDesktop;
  bool get _backgroundSupported => Platform.isAndroid && !isOhos;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = await _store.load();
    final ohosBackground = await _ohosBackgroundStore.load();
    if (mounted) {
      setState(() {
        _settings = settings;
        _ohosBackground = ohosBackground;
      });
    }
    if (isOhos) {
      await NoticeNotificationService.instance.setOhosBackgroundProtection(
        download: ohosBackground.download,
        location: ohosBackground.location,
        pip: ohosBackground.pip,
        notification: ohosBackground.notification,
      );
    }
    await _refreshPermissions();
    if (mounted) {
      setState(() => _loading = false);
    }
  }

  Future<void> _refreshPermissions() async {
    var notification = false;
    var battery = false;
    try {
      notification =
          await NoticeNotificationService.instance.notificationsEnabled();
    } catch (_) {
      notification = false;
    }
    try {
      battery = await NoticeNotificationService.instance
          .isIgnoringBatteryOptimizations();
    } catch (_) {
      battery = false;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _notificationGranted = notification;
      _batteryIgnored = battery;
    });
  }

  Future<void> _save(NoticePushSettings next) {
    if (!mounted) {
      return Future<void>.value();
    }
    setState(() => _settings = next);
    _saveQueue = _saveQueue.then((_) async {
      try {
        await _store.save(next);
        await NoticePushRuntime.instance.apply(next);
      } catch (_) {
        // 下一轮切换仍要能继续保存，不能因为一次失败把队列卡死。
      }
    });
    return _saveQueue;
  }

  Future<bool> _ensureNotificationPermission() async {
    if (!_localMobile) {
      return true;
    }
    final service = NoticeNotificationService.instance;
    if (await service.notificationsEnabled()) {
      return true;
    }
    final granted = await service.requestNotificationPermission();
    if (!mounted) {
      return false;
    }
    setState(() => _notificationGranted = granted);
    return granted;
  }

  Future<void> _setEnabled(bool value) async {
    if (value) {
      final granted = await _ensureNotificationPermission();
      if (!granted) {
        if (mounted) {
          context.localizations().noticePushPermissionDenied.toast();
        }
        return;
      }
    }
    await _save(_settings.copyWith(enabled: value));
    await _refreshPermissions();
  }

  Future<void> _saveOhosBackground(OhosBackgroundSettings next) {
    if (!mounted) {
      return Future<void>.value();
    }
    setState(() => _ohosBackground = next);
    _saveQueue = _saveQueue.then((_) async {
      try {
        await _ohosBackgroundStore.save(next);
        await NoticeNotificationService.instance.setOhosBackgroundProtection(
          download: next.download,
          location: next.location,
          pip: next.pip,
          notification: next.notification,
        );
      } catch (_) {
        // 保持队列可继续，下一次切换会重新写入。
      }
    });
    return _saveQueue;
  }

  Future<void> _setBackgroundKeepalive(bool value) async {
    if (value) {
      if (_localMobile) {
        await _ensureNotificationPermission();
      }
      final service = NoticeNotificationService.instance;
      try {
        if (!_batteryIgnored) {
          await service.requestIgnoreBatteryOptimizations();
        }
      } catch (_) {
        // 厂商系统没有对应设置页时，仍保留开关，状态行会继续显示未允许。
      }
    }
    await _save(_settings.copyWith(backgroundKeepalive: value));
    await _refreshPermissions();
  }

  Future<void> _requestBatteryOptimization() async {
    try {
      await NoticeNotificationService.instance
          .requestIgnoreBatteryOptimizations();
    } catch (_) {
      // 忽略厂商设置页不存在的情况。
    }
    await _refreshPermissions();
  }

  Future<void> _setInterval() async {
    final localizations = context.localizations();
    final selected = await showChoiceDialog<int>(
      context: context,
      title: localizations.noticePushInterval,
      selected: _settings.intervalMinutes,
      options: <(int, String)>[
        for (final minutes in NoticePushSettings.intervalOptions)
          (minutes, localizations.everyMinutes(minutes)),
      ],
    );
    if (selected == null || !mounted) {
      return;
    }
    await _save(_settings.copyWith(intervalMinutes: selected));
  }

  Future<void> _testNotification() async {
    final localizations = context.localizations();
    final ok = await NoticeNotificationService.instance
        .showTestNotification();
    if (!mounted) {
      return;
    }
    if (ok) {
      localizations.noticePushTestSent.toast();
    } else {
      localizations.noticePushPermissionDenied.toast();
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(localizations.noticePushSettings),
      ),
      body: _loading
          ? const Center(child: AppLoadingIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  clipBehavior: Clip.hardEdge,
                  child: Column(
                    children: [
                      SwitchListTile(
                        secondary: const Icon(Icons.notifications_active_rounded),
                        title: Text(localizations.noticePushEnable),
                        subtitle: Text(localizations.noticePushEnableHint),
                        value: _settings.enabled,
                        onChanged: _setEnabled,
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        secondary: const Icon(Icons.people_alt_rounded),
                        title: Text(localizations.noticePushAllAccounts),
                        subtitle: Text(
                          localizations.noticePushAllAccountsHint,
                        ),
                        value: _settings.allAccounts,
                        onChanged: (value) async {
                          await _save(
                            _settings.copyWith(allAccounts: value),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  clipBehavior: Clip.hardEdge,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            localizations.noticePushTypes,
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                        ),
                      ),
                      SwitchListTile(
                        secondary: const Icon(Icons.auto_stories_rounded),
                        title: Text(localizations.noticePushNovelUpdate),
                        value: _settings.novelEnabled,
                        onChanged: _settings.enabled
                            ? (value) async {
                                await _save(
                                  _settings.copyWithType(
                                    NoticeTab.novelUpdate,
                                    value,
                                  ),
                                );
                              }
                            : null,
                      ),
                      SwitchListTile(
                        secondary: const Icon(Icons.campaign_rounded),
                        title: Text(localizations.noticePushSystem),
                        value: _settings.systemEnabled,
                        onChanged: _settings.enabled
                            ? (value) async {
                                await _save(
                                  _settings.copyWithType(
                                    NoticeTab.system,
                                    value,
                                  ),
                                );
                              }
                            : null,
                      ),
                      SwitchListTile(
                        secondary: const Icon(Icons.reply_rounded),
                        title: Text(localizations.noticePushReply),
                        value: _settings.replyEnabled,
                        onChanged: _settings.enabled
                            ? (value) async {
                                await _save(
                                  _settings.copyWithType(
                                    NoticeTab.reply,
                                    value,
                                  ),
                                );
                              }
                            : null,
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.schedule_rounded),
                        title: Text(localizations.noticePushInterval),
                        subtitle: Text(
                          localizations.everyMinutes(
                            _settings.intervalMinutes,
                          ),
                        ),
                        onTap: _setInterval,
                      ),
                      SwitchListTile(
                        secondary: const Icon(Icons.visibility_off_rounded),
                        title: Text(localizations.noticePushHideContent),
                        subtitle: Text(
                          localizations.noticePushHideContentHint,
                        ),
                        value: _settings.hideContent,
                        onChanged: (value) async {
                          await _save(
                            _settings.copyWith(hideContent: value),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  clipBehavior: Clip.hardEdge,
                  child: Column(
                    children: [
                      if (_localMobile)
                        ListTile(
                          leading: const Icon(Icons.notifications_rounded),
                          title: Text(
                            localizations.noticePushNotificationPermission,
                          ),
                          subtitle: Text(
                            _notificationGranted
                                ? localizations.noticePushNotificationPermissionOn
                                : localizations
                                    .noticePushNotificationPermissionOff,
                          ),
                          trailing: _notificationGranted
                              ? null
                              : TextButton(
                                  onPressed: () async {
                                    final granted =
                                        await _ensureNotificationPermission();
                                    if (!granted && mounted) {
                                      localizations
                                          .noticePushPermissionDenied
                                          .toast();
                                    }
                                  },
                                  child: Text(
                                    localizations.noticePushNotificationGrant,
                                  ),
                                ),
                        ),
                      if (_backgroundSupported) ...[
                        SwitchListTile(
                          secondary: const Icon(Icons.power_settings_new_rounded),
                          title: Text(localizations.noticePushBackground),
                          subtitle: Text(localizations.noticePushBackgroundHint),
                          value: _settings.backgroundKeepalive,
                          onChanged: _setBackgroundKeepalive,
                        ),
                        ListTile(
                          leading: const Icon(Icons.battery_alert_rounded),
                          title: Text(
                            localizations.noticePushBatteryOptimization,
                          ),
                          subtitle: Text(
                            _batteryIgnored
                                ? localizations.noticePushBatteryOptimizationOn
                                : localizations.noticePushBatteryOptimizationOff,
                          ),
                          trailing: _batteryIgnored
                              ? null
                              : TextButton(
                                  onPressed: _requestBatteryOptimization,
                                  child: Text(localizations.noticePushAllow),
                                ),
                        ),
                      ] else if (isOhos) ...[
                        ListTile(
                          leading: const Icon(Icons.shield_outlined),
                          title: Text(
                            localizations.ohosBackgroundProtection,
                          ),
                          subtitle: Text(localizations.ohosBackgroundHint),
                        ),
                        SwitchListTile(
                          secondary: const Icon(Icons.download_rounded),
                          title: Text(localizations.ohosBackgroundDownload),
                          subtitle: Text(
                            localizations.ohosBackgroundDownloadHint,
                          ),
                          value: _ohosBackground.download,
                          onChanged: (value) async {
                            if (value) {
                              final denied = context
                                  .localizations()
                                  .noticePushPermissionDenied;
                              final granted =
                                  await _ensureNotificationPermission();
                              if (!granted) {
                                if (mounted) {
                                  denied.toast();
                                }
                                return;
                              }
                            }
                            await _saveOhosBackground(
                              _ohosBackground.copyWith(
                                download: value,
                                location: value
                                    ? false
                                    : _ohosBackground.location,
                              ),
                            );
                          },
                        ),
                        SwitchListTile(
                          secondary: const Icon(Icons.location_on_outlined),
                          title: Text(localizations.ohosBackgroundLocation),
                          subtitle: Text(
                            localizations.ohosBackgroundLocationHint,
                          ),
                          value: _ohosBackground.location,
                          onChanged: (value) async {
                            if (value) {
                              final denied = context
                                  .localizations()
                                  .ohosBackgroundLocationDenied;
                              final granted = await NoticeNotificationService
                                  .instance
                                  .requestOhosBackgroundLocationPermission();
                              if (!granted) {
                                if (mounted) {
                                  denied.toast();
                                }
                                return;
                              }
                            }
                            await _saveOhosBackground(
                              _ohosBackground.copyWith(
                                location: value,
                                download: value
                                    ? false
                                    : _ohosBackground.download,
                              ),
                            );
                          },
                        ),
                        SwitchListTile(
                          secondary: const Icon(
                            Icons.picture_in_picture_alt_rounded,
                          ),
                          title: Text(localizations.ohosBackgroundPip),
                          subtitle: Text(localizations.ohosBackgroundPipHint),
                          value: _ohosBackground.pip,
                          onChanged: (value) async {
                            await _saveOhosBackground(
                              _ohosBackground.copyWith(pip: value),
                            );
                          },
                        ),
                        SwitchListTile(
                          secondary: const Icon(
                            Icons.notifications_active_outlined,
                          ),
                          title: Text(
                            localizations.ohosBackgroundNotification,
                          ),
                          subtitle: Text(
                            localizations.ohosBackgroundNotificationHint,
                          ),
                          value: _ohosBackground.notification,
                          onChanged: (value) async {
                            if (value) {
                              final denied = context
                                  .localizations()
                                  .noticePushPermissionDenied;
                              final granted =
                                  await _ensureNotificationPermission();
                              if (!granted) {
                                if (mounted) {
                                  denied.toast();
                                }
                                return;
                              }
                            }
                            await _saveOhosBackground(
                              _ohosBackground.copyWith(notification: value),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  clipBehavior: Clip.hardEdge,
                  child: ListTile(
                    leading: const Icon(Icons.send_rounded),
                    title: Text(localizations.noticePushTest),
                    onTap: _testNotification,
                  ),
                ),
              ],
            ),
    );
  }
}

import 'package:shared_preferences/shared_preferences.dart';

/// 鸿蒙四种后台保护方式的设备本地开关。
///
/// 下载与定位互斥（同一时刻只能有一个长时任务），画中画和常驻通知
/// 可以叠加。按照 ClashBox 的后台保护逻辑，这些开关不参与 WebDAV 同步。
class OhosBackgroundSettings {
  const OhosBackgroundSettings({
    this.download = false,
    this.location = false,
    this.pip = false,
    this.notification = false,
  });

  final bool download;
  final bool location;
  final bool pip;
  final bool notification;

  OhosBackgroundSettings copyWith({
    bool? download,
    bool? location,
    bool? pip,
    bool? notification,
  }) {
    return OhosBackgroundSettings(
      download: download ?? this.download,
      location: location ?? this.location,
      pip: pip ?? this.pip,
      notification: notification ?? this.notification,
    );
  }

  bool get anyEnabled => download || location || pip || notification;
}

class OhosBackgroundSettingsStore {
  const OhosBackgroundSettingsStore();

  static const String downloadKey = 'ohos_background_download';
  static const String locationKey = 'ohos_background_location';
  static const String pipKey = 'ohos_background_pip';
  static const String notificationKey = 'ohos_background_notification';

  Future<OhosBackgroundSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final download = prefs.getBool(downloadKey) ?? false;
    final location = prefs.getBool(locationKey) ?? false;
    return OhosBackgroundSettings(
      // 存储层也保证互斥，避免旧数据同时打开两个互斥模式。
      download: download,
      location: download ? false : location,
      pip: prefs.getBool(pipKey) ?? false,
      notification: prefs.getBool(notificationKey) ?? false,
    );
  }

  Future<void> save(OhosBackgroundSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(downloadKey, settings.download);
    await prefs.setBool(
      locationKey,
      settings.download ? false : settings.location,
    );
    await prefs.setBool(pipKey, settings.pip);
    await prefs.setBool(notificationKey, settings.notification);
  }
}

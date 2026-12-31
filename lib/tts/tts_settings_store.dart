import 'dart:convert';

import 'package:masiro/data/sync/sync_events.dart';
import 'package:masiro/tts/tts_custom_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 听书偏好。使用单个 SharedPreferences JSON，custom 中的 endpoint/key
/// 等用户填写信息也会随该值进入 WebDAV 快照和完整备份。
class TtsSettings {
  const TtsSettings({
    this.source = 'online',
    this.rate = 1.0,
    this.edgeVoiceByLanguage = const <String, String>{
      'chinese': 'zh-CN-XiaoxiaoNeural',
      'japanese': 'ja-JP-NanamiNeural',
      'korean': 'ko-KR-SunHiNeural',
      'other': 'en-US-AriaNeural',
    },
    this.systemVoiceByLanguage = const <String, String>{},
    this.systemLocaleByLanguage = const <String, String>{},
    this.systemEngine = '',
    this.playAfterLeavingReader = false,
    this.ttsWidgetStyle = '',
    this.custom = const TtsCustomConfig(),
  });

  static const TtsSettings defaults = TtsSettings();

  final String source;
  final double rate;
  final Map<String, String> edgeVoiceByLanguage;
  final Map<String, String> systemVoiceByLanguage;
  final Map<String, String> systemLocaleByLanguage;
  final String systemEngine;
  final bool playAfterLeavingReader;
  /// 桌面听书卡片样式：'' 跟随平台默认，mask 黑色遮罩，gradient 渐变遮罩。
  final String ttsWidgetStyle;
  final TtsCustomConfig custom;

  TtsSettings copyWith({
    String? source,
    double? rate,
    Map<String, String>? edgeVoiceByLanguage,
    Map<String, String>? systemVoiceByLanguage,
    Map<String, String>? systemLocaleByLanguage,
    String? systemEngine,
    bool? playAfterLeavingReader,
    String? ttsWidgetStyle,
    TtsCustomConfig? custom,
  }) {
    return TtsSettings(
      source: source ?? this.source,
      rate: (rate ?? this.rate).clamp(0.5, 3.0).toDouble(),
      edgeVoiceByLanguage:
          edgeVoiceByLanguage ?? this.edgeVoiceByLanguage,
      systemVoiceByLanguage:
          systemVoiceByLanguage ?? this.systemVoiceByLanguage,
      systemLocaleByLanguage:
          systemLocaleByLanguage ?? this.systemLocaleByLanguage,
      systemEngine: systemEngine ?? this.systemEngine,
      playAfterLeavingReader:
          playAfterLeavingReader ?? this.playAfterLeavingReader,
      ttsWidgetStyle: ttsWidgetStyle ?? this.ttsWidgetStyle,
      custom: custom ?? this.custom,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'source': source,
        'rate': rate,
        'edgeVoiceByLanguage': edgeVoiceByLanguage,
        'systemVoiceByLanguage': systemVoiceByLanguage,
        'systemLocaleByLanguage': systemLocaleByLanguage,
        'systemEngine': systemEngine,
        'playAfterLeavingReader': playAfterLeavingReader,
        'ttsWidgetStyle': ttsWidgetStyle,
        'custom': custom.toJson(),
      };

  factory TtsSettings.fromJson(Object? raw) {
    if (raw is! Map) return defaults;
    Map<String, String> stringMap(Object? value) {
      if (value is! Map) return const <String, String>{};
      return <String, String>{
        for (final entry in value.entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      };
    }

    final rate = raw['rate'];
    final source = raw['source'];
    return TtsSettings(
      source: source is String && source.isNotEmpty ? source : 'online',
      rate: rate is num ? rate.toDouble().clamp(0.5, 3.0).toDouble() : 1.0,
      edgeVoiceByLanguage: stringMap(raw['edgeVoiceByLanguage']).isEmpty
          ? defaults.edgeVoiceByLanguage
          : stringMap(raw['edgeVoiceByLanguage']),
      systemVoiceByLanguage: stringMap(raw['systemVoiceByLanguage']),
      systemLocaleByLanguage: stringMap(raw['systemLocaleByLanguage']),
      systemEngine:
          raw['systemEngine'] is String ? raw['systemEngine'] as String : '',
      playAfterLeavingReader: raw['playAfterLeavingReader'] == true,
      ttsWidgetStyle: raw['ttsWidgetStyle'] is String
          ? raw['ttsWidgetStyle'] as String
          : '',
      custom: TtsCustomConfig.fromJson(raw['custom']),
    );
  }
}

class TtsSettingsStore {
  const TtsSettingsStore();

  /// 该 key 不匹配设备本地前缀，所以 syncCategoryForPreferenceKey 会将其归入
  /// appSettings，随 WebDAV 同步；完整备份会包含所有 prefs，也包括它。
  static const String preferenceKey = 'tts_preferences_v1';

  Future<TtsSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(preferenceKey);
    if (raw == null || raw.isEmpty) return TtsSettings.defaults;
    try {
      return TtsSettings.fromJson(jsonDecode(raw));
    } catch (_) {
      return TtsSettings.defaults;
    }
  }

  Future<void> save(TtsSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(preferenceKey, jsonEncode(settings.toJson()));
    SyncEvents.instance.preferenceChanged(preferenceKey);
  }

  Future<void> clearCustom() async {
    final current = await load();
    await save(current.copyWith(custom: const TtsCustomConfig()));
  }
}

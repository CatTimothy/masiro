import 'dart:convert';

/// 用户自定义 SSML TTS 的配置。
///
/// 全部字段都保存在 SharedPreferences 里（不是 SecureStorage），这样它们会
/// 一起进入 WebDAV 同步和完整备份；这是产品明确要求的行为。
enum TtsCustomAuthMode { none, azureKey, bearer }

class TtsCustomConfig {
  const TtsCustomConfig({
    this.endpoint = '',
    this.voiceId = '',
    this.displayName = '自定义语音',
    this.locale = 'zh-CN',
    this.authMode = TtsCustomAuthMode.none,
    this.credential = '',
    this.audioFormat = 'audio-24khz-48kbitrate-mono-mp3',
  });

  final String endpoint;
  final String voiceId;
  final String displayName;
  final String locale;
  final TtsCustomAuthMode authMode;
  final String credential;
  final String audioFormat;

  bool get isConfigured =>
      endpoint.trim().isNotEmpty &&
      voiceId.trim().isNotEmpty &&
      locale.trim().isNotEmpty;

  TtsCustomConfig copyWith({
    String? endpoint,
    String? voiceId,
    String? displayName,
    String? locale,
    TtsCustomAuthMode? authMode,
    String? credential,
    String? audioFormat,
  }) {
    return TtsCustomConfig(
      endpoint: endpoint ?? this.endpoint,
      voiceId: voiceId ?? this.voiceId,
      displayName: displayName ?? this.displayName,
      locale: locale ?? this.locale,
      authMode: authMode ?? this.authMode,
      credential: credential ?? this.credential,
      audioFormat: audioFormat ?? this.audioFormat,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'endpoint': endpoint,
        'voiceId': voiceId,
        'displayName': displayName,
        'locale': locale,
        'authMode': authMode.name,
        'credential': credential,
        'audioFormat': audioFormat,
      };

  factory TtsCustomConfig.fromJson(Object? raw) {
    if (raw is! Map) return const TtsCustomConfig();
    final modeName = raw['authMode'];
    final mode = TtsCustomAuthMode.values.firstWhere(
      (item) => item.name == modeName,
      orElse: () => TtsCustomAuthMode.none,
    );
    return TtsCustomConfig(
      endpoint: raw['endpoint'] is String ? raw['endpoint'] as String : '',
      voiceId: raw['voiceId'] is String ? raw['voiceId'] as String : '',
      displayName: raw['displayName'] is String
          ? raw['displayName'] as String
          : '自定义语音',
      locale: raw['locale'] is String ? raw['locale'] as String : 'zh-CN',
      authMode: mode,
      credential: raw['credential'] is String ? raw['credential'] as String : '',
      audioFormat: raw['audioFormat'] is String
          ? raw['audioFormat'] as String
          : 'audio-24khz-48kbitrate-mono-mp3',
    );
  }

  String encode() => jsonEncode(toJson());

  factory TtsCustomConfig.decode(String raw) {
    try {
      return TtsCustomConfig.fromJson(jsonDecode(raw));
    } catch (_) {
      return const TtsCustomConfig();
    }
  }
}

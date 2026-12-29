import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:masiro/tts/core/reader_language_segments.dart';
import 'package:masiro/tts/core/reader_speech_session.dart';
import 'package:masiro/tts/core/reader_tts_core.dart';
import 'package:masiro/tts/providers/edge_speech.dart';
import 'package:masiro/tts/tts_custom_config.dart';

class TtsSynthesisException implements Exception {
  const TtsSynthesisException(this.message);
  final String message;
  @override
  String toString() => message;
}

class SystemTtsVoiceOption {
  const SystemTtsVoiceOption({
    required this.name,
    required this.locale,
  });

  final String name;
  final String locale;

  String get label => '$name ($locale)';
}

/// 与系统 TTS 插件交互的共享入口：设置页列音色、朗读时合成分段都走这里，
/// 避免创建多个 FlutterTts 实例。
class SystemTtsBridge {
  SystemTtsBridge._();

  static final FlutterTts _tts = FlutterTts();

  static FlutterTts get tts => _tts;

  static Future<List<SystemTtsVoiceOption>> voices() async {
    try {
      final raw = await _tts.getVoices;
      if (raw is! List) return const [];
      final result = <SystemTtsVoiceOption>[];
      for (final item in raw) {
        if (item is Map) {
          final name = item['name'];
          final locale = item['locale'];
          if (name is String &&
              name.trim().isNotEmpty &&
              locale is String &&
              locale.trim().isNotEmpty) {
            result.add(SystemTtsVoiceOption(
              name: name.trim(),
              locale: locale.trim(),
            ));
          }
        }
      }
      result.sort((a, b) {
        final byLocale = a.locale.compareTo(b.locale);
        return byLocale != 0 ? byLocale : a.name.compareTo(b.name);
      });
      return result;
    } catch (_) {
      return const [];
    }
  }

  static Future<List<String>> engines() async {
    if (!Platform.isAndroid) return const [];
    try {
      final raw = await _tts.getEngines;
      if (raw is! List) return const [];
      final result = <String>[];
      for (final item in raw) {
        if (item is String && item.trim().isNotEmpty) {
          result.add(item.trim());
        } else if (item is Map) {
          final label = item['label'] ?? item['name'];
          if (label is String && label.trim().isNotEmpty) {
            result.add(label.trim());
          }
        }
      }
      result.sort();
      return result;
    } catch (_) {
      return const [];
    }
  }
}

class EdgeTtsSynthesizer implements SpeechAudioSynthesizer {
  EdgeTtsSynthesizer({EdgeSpeechClient? client})
      : _client = client ?? EdgeSpeechClient();

  final EdgeSpeechClient _client;

  @override
  Future<File> synthesize(
    String text,
    SpeechSynthesisConfig config,
    String cachePath,
  ) async {
    if (config.source != 'edge') {
      throw ArgumentError.value(config.source, 'source', 'Expected edge TTS');
    }
    final voice = edgeVoiceForText(text, config);
    final bytes = await _client.synthesize(
      text,
      voice,
      rate: config.rate,
    );
    final file = File(cachePath);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }
}

class SystemTtsSynthesizer implements SpeechAudioSynthesizer {
  Future<void> _tail = Future<void>.value();

  Future<T> _serialize<T>(Future<T> Function() run) {
    final previous = _tail;
    final future = previous.catchError((Object _) {}).then((_) => run());
    _tail = future.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return future;
  }

  @override
  Future<File> synthesize(
    String text,
    SpeechSynthesisConfig config,
    String cachePath,
  ) {
    return _serialize(() => _synthesizeOnce(text, config, cachePath));
  }

  Future<File> _synthesizeOnce(
    String text,
    SpeechSynthesisConfig config,
    String cachePath,
  ) async {
    if (config.source != 'system') {
      throw ArgumentError.value(config.source, 'source', 'Expected system TTS');
    }
    final tts = SystemTtsBridge.tts;
    final language = const ReaderLanguageSegments()
        .classify(<TtsSegment>[
          TtsSegment(
            blockIndex: 0,
            startOffset: 0,
            endOffset: text.length,
            text: text,
          ),
        ])
        .first
        .language
        .name;
    final voices = _stringMap(config.options['voiceByLanguage']);
    final locales = _stringMap(config.options['localeByLanguage']);
    final engine = config.options['engine'];
    final selectedVoice = voices[language]?.trim();
    final selectedLocale = locales[language]?.trim() ??
        config.language.trim();
    try {
      if (Platform.isAndroid &&
          engine is String &&
          engine.trim().isNotEmpty) {
        await tts.setEngine(engine.trim());
      }
      if (selectedLocale.isNotEmpty) {
        await tts.setLanguage(selectedLocale);
      }
      if (selectedVoice != null && selectedVoice.isNotEmpty) {
        await tts.setVoice(<String, String>{
          'name': selectedVoice,
          if (selectedLocale.isNotEmpty) 'locale': selectedLocale,
        });
      } else {
        await tts.clearVoice();
      }
      await tts.setSpeechRate(config.rate.clamp(0.5, 3.0).toDouble());
      await tts.synthesizeToFile(text, cachePath, true);
    } on PlatformException catch (error) {
      throw TtsSynthesisException(
        '系统语音合成失败：${error.message ?? error.code}',
      );
    } catch (error) {
      throw TtsSynthesisException('系统语音合成失败：$error');
    }
    final file = File(cachePath);
    if (!await file.exists() || await file.length() == 0) {
      throw const TtsSynthesisException('系统语音合成没有生成音频文件');
    }
    return file;
  }
}

class CustomTtsSynthesizer implements SpeechAudioSynthesizer {
  CustomTtsSynthesizer({
    required this.config,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final TtsCustomConfig config;
  final http.Client _client;

  @override
  Future<File> synthesize(
    String text,
    SpeechSynthesisConfig speechConfig,
    String cachePath,
  ) async {
    if (speechConfig.source != 'custom') {
      throw ArgumentError.value(
        speechConfig.source,
        'source',
        'Expected custom TTS',
      );
    }
    final endpoint = config.endpoint.trim();
    final voice = config.voiceId.trim();
    final locale = config.locale.trim();
    final apiKey = config.credential.trim();
    final uri = Uri.tryParse(endpoint);
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const TtsSynthesisException('自定义 TTS 地址必须是 HTTPS 地址');
    }
    if (voice.isEmpty || locale.isEmpty) {
      throw const TtsSynthesisException('自定义 TTS 需要填写音色和语言');
    }
    if (config.authMode != TtsCustomAuthMode.none && apiKey.isEmpty) {
      throw const TtsSynthesisException('自定义 TTS 需要填写访问密钥');
    }
    final ratePercent = ((speechConfig.rate.clamp(0.5, 3.0) - 1.0) * 100).round();
    final rateValue = '${ratePercent >= 0 ? '+' : ''}$ratePercent%';
    final escape = const HtmlEscape().convert;
    final ssml =
        '<speak version="1.0" xmlns="http://www.w3.org/2001/10/synthesis" xml:lang="${escape(locale)}">'
        '<voice name="${escape(voice)}"><prosody rate="$rateValue">${escape(text)}</prosody></voice></speak>';
    final headers = <String, String>{
      'Content-Type': 'application/ssml+xml',
      'X-Microsoft-OutputFormat': config.audioFormat.trim().isEmpty
          ? 'audio-24khz-48kbitrate-mono-mp3'
          : config.audioFormat.trim(),
      'User-Agent': 'Masiro-Custom-TTS',
    };
    switch (config.authMode) {
      case TtsCustomAuthMode.none:
        break;
      case TtsCustomAuthMode.azureKey:
        headers['Ocp-Apim-Subscription-Key'] = apiKey;
        break;
      case TtsCustomAuthMode.bearer:
        headers['Authorization'] = 'Bearer $apiKey';
        break;
    }
    try {
      final response = await _client
          .post(uri, headers: headers, body: ssml)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw TtsSynthesisException(
          '自定义语音服务返回 HTTP ${response.statusCode}',
        );
      }
      final contentType =
          response.headers['content-type']?.toLowerCase() ?? '';
      if (!contentType.startsWith('audio/')) {
        throw const TtsSynthesisException('自定义语音服务没有返回音频');
      }
      if (response.bodyBytes.isEmpty) {
        throw const TtsSynthesisException('自定义语音服务返回了空音频');
      }
      final file = File(cachePath);
      await file.parent.create(recursive: true);
      await file.writeAsBytes(response.bodyBytes, flush: true);
      return file;
    } on TtsSynthesisException {
      rethrow;
    } on TimeoutException {
      throw const TtsSynthesisException('自定义语音服务请求超时');
    } catch (error) {
      throw TtsSynthesisException('自定义语音服务请求失败：$error');
    }
  }
}

Map<String, String> _stringMap(Object? value) {
  if (value is! Map) return const <String, String>{};
  return <String, String>{
    for (final entry in value.entries)
      if (entry.key is String && entry.value is String)
        entry.key as String: entry.value as String,
  };
}

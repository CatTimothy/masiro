import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:masiro/tts/core/reader_language_segments.dart';
import 'package:masiro/tts/core/reader_speech_session.dart';
import 'package:masiro/tts/core/reader_tts_core.dart';
import 'package:masiro/tts/providers/edge_speech.dart';
import 'package:masiro/tts/tts_custom_config.dart';
import 'package:masiro/tts/tts_log.dart';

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

class SystemTtsEngineOption {
  const SystemTtsEngineOption({
    required this.package,
    required this.label,
  });

  final String package;
  final String label;
}

/// 与系统 TTS 插件交互的共享入口：设置页列音色、朗读时合成分段都走这里，
/// 避免创建多个 FlutterTts 实例。
class SystemTtsBridge {
  SystemTtsBridge._();

  static final FlutterTts _tts = FlutterTts();
  static const MethodChannel _engineChannel =
      MethodChannel('com.qingnovel.masiro/tts');
  static Future<void> _tail = Future<void>.value();
  static Future<void>? _warmup;
  static String? _configuredEngine;

  static FlutterTts get tts => _tts;

  /// 所有系统 TTS 调用共享一个串行队列，不能因为每次重新开始 TTS
  /// 就创建新的合成器实例并发操作同一个 FlutterTts。
  static Future<T> serialize<T>(Future<T> Function() run) {
    final previous = _tail;
    final future = previous.catchError((Object _) {}).then((_) => run());
    _tail = future.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return future;
  }

  static Future<void> ensureReady() {
    if (Platform.isLinux || Platform.isWindows) {
      return Future<void>.value();
    }
    return _warmup ??= () async {
      try {
        await _tts.awaitSpeakCompletion(true);
      } catch (_) {}
      try {
        // getVoices 会让 Android TTS 引擎走完初始化流程；结果本身不重要。
        await _tts.getVoices;
      } catch (_) {}
      TtsLog.i('system-tts warmup finished');
    }();
  }

  static Future<void> setEngineOnce(String? engine) async {
    final name = engine?.trim() ?? '';
    if (!Platform.isAndroid ||
        name.isEmpty ||
        name == _configuredEngine) {
      return;
    }
    await _tts.setEngine(name);
    _configuredEngine = name;
    TtsLog.i('system-tts engine=$name');
  }

  static Future<List<SystemTtsVoiceOption>> voices() async {
    if (Platform.isLinux) return _linuxSystemTtsVoices();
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

  static Future<List<SystemTtsEngineOption>> engines() async {
    if (!Platform.isAndroid) return const [];
    try {
      final raw = await _tts.getEngines;
      if (raw is! List) return const [];
      final packages = <String>[];
      for (final item in raw) {
        if (item is String && item.trim().isNotEmpty) {
          packages.add(item.trim());
        } else if (item is Map) {
          final name = item['name'] ?? item['label'];
          if (name is String && name.trim().isNotEmpty) {
            packages.add(name.trim());
          }
        }
      }
      if (packages.isEmpty) return const [];
      Map<dynamic, dynamic> labels = const {};
      try {
        final rawLabels = await _engineChannel.invokeMethod<Object>(
          'ttsEngineLabels',
          <String, Object>{'packages': packages},
        );
        if (rawLabels is Map) labels = rawLabels;
      } catch (_) {
        labels = const {};
      }
      final result = <SystemTtsEngineOption>[];
      for (final package in packages) {
        final rawLabel = labels[package];
        final label = rawLabel is String && rawLabel.trim().isNotEmpty
            ? rawLabel.trim()
            : package;
        result.add(SystemTtsEngineOption(package: package, label: label));
      }
      result.sort((a, b) => a.label.compareTo(b.label));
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
  @override
  Future<File> synthesize(
    String text,
    SpeechSynthesisConfig config,
    String cachePath,
  ) {
    return SystemTtsBridge.serialize(
      () => _synthesizeWithRetry(text, config, cachePath),
    );
  }

  Future<File> _synthesizeWithRetry(
    String text,
    SpeechSynthesisConfig config,
    String cachePath,
  ) async {
    if (config.source != 'system') {
      throw ArgumentError.value(config.source, 'source', 'Expected system TTS');
    }
    if (Platform.isLinux) {
      return _synthesizeLinux(text, config, cachePath);
    }
    if (Platform.isWindows) {
      return _synthesizeWindows(text, config, cachePath);
    }
    await SystemTtsBridge.ensureReady();
    final voiceMaps = _stringMap(config.options['voiceByLanguage']);
    final localeMaps = _stringMap(config.options['localeByLanguage']);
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
    final selectedVoice = voiceMaps[language]?.trim();
    final selectedLocale = localeMaps[language]?.trim() ?? config.language.trim();
    final engine = config.options['engine'];
    Object? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final file = File(cachePath);
        if (await file.exists()) {
          try { await file.delete(); } catch (_) {}
        }
        TtsLog.i(
          'system-tts synth begin attempt=${attempt + 1} '
          'chars=${text.length} locale=$selectedLocale '
          'voice=${selectedVoice ?? ''}',
        );
        await SystemTtsBridge.setEngineOnce(engine is String ? engine : null);
        final tts = SystemTtsBridge.tts;
        if (selectedLocale.isNotEmpty) {
          await tts.setLanguage(selectedLocale);
        }
        if (selectedVoice != null && selectedVoice.isNotEmpty) {
          await tts.setVoice(<String, String>{
            'name': selectedVoice,
            if (selectedLocale.isNotEmpty) 'locale': selectedLocale,
          });
        } else if (Platform.isAndroid || Platform.isIOS) {
          await tts.clearVoice();
        }
        await tts.setSpeechRate(config.rate.clamp(0.5, 3.0).toDouble());
        await tts.synthesizeToFile(text, cachePath, true);
        final ready = await _waitForValidWav(file);
        if (ready != null) {
          TtsLog.i('system-tts synth ok attempt=${attempt + 1} bytes=${await ready.length()}');
          return ready;
        }
        lastError = const TtsSynthesisException('系统语音合成没有生成有效的音频文件');
        TtsLog.e('system-tts attempt=${attempt + 1} invalid/missing file');
      } on PlatformException catch (error) {
        lastError = TtsSynthesisException(
          '系统语音合成失败：${error.message ?? error.code}',
        );
        TtsLog.e('system-tts attempt=${attempt + 1} platform error', error: error);
      } catch (error) {
        lastError = TtsSynthesisException('系统语音合成失败：$error');
        TtsLog.e('system-tts attempt=${attempt + 1} failed', error: error);
      }
      if (attempt < 2) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    }
    throw lastError is TtsSynthesisException
        ? lastError
        : TtsSynthesisException('系统语音合成失败：$lastError');
  }

  Future<File> _synthesizeLinux(
    String text,
    SpeechSynthesisConfig config,
    String cachePath,
  ) async {
    final exe = await _linuxTtsExecutable();
    if (exe == null) {
      throw const TtsSynthesisException(
        'Linux 系统语音合成需要安装 espeak-ng 或 espeak',
      );
    }
    final selectedVoice = _selectedSystemVoice(text, config);
    final file = File(cachePath);
    await file.parent.create(recursive: true);
    if (await file.exists()) {
      try {
        await file.delete();
      } catch (_) {}
    }
    final args = <String>[
      '-w',
      cachePath,
      '-s',
      '${(175 * config.rate.clamp(0.5, 3.0)).round().clamp(80, 450)}',
    ];
    if (selectedVoice.isNotEmpty) args.addAll(<String>['-v', selectedVoice]);
    args.add(text);
    final result = await Process.run(
      exe,
      args,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    ).timeout(const Duration(seconds: 20));
    if (result.exitCode != 0 || !await file.exists() || await file.length() <= 44) {
      throw TtsSynthesisException(
        'Linux 系统语音合成失败：${result.stderr.toString().trim()}',
      );
    }
    return file;
  }

  Future<File> _synthesizeWindows(
    String text,
    SpeechSynthesisConfig config,
    String cachePath,
  ) async {
    final selectedVoice = _selectedSystemVoice(text, config);
    final file = File(cachePath);
    await file.parent.create(recursive: true);
    if (await file.exists()) {
      try {
        await file.delete();
      } catch (_) {}
    }
    final encoded = base64Encode(utf8.encode(text));
    final rate = ((config.rate.clamp(0.5, 3.0) - 1.0) * 5).round().clamp(-10, 10);
    final voiceArg = selectedVoice.isEmpty
        ? ''
        : "try { \$s.SelectVoice('${selectedVoice.replaceAll("'", "''")}') } catch { }";
    final pathArg = cachePath.replaceAll("'", "''");
    final script = '''
\$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Speech
\$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
\$s.Rate = $rate
$voiceArg
\$s.SetOutputToWaveFile('$pathArg')
\$text = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('$encoded'))
\$s.Speak(\$text)
\$s.Dispose()
''';
    final result = await Process.run(
      'powershell',
      <String>['-NoProfile', '-NonInteractive', '-Command', script],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    ).timeout(const Duration(seconds: 30));
    if (result.exitCode != 0 || !await file.exists() || await file.length() <= 44) {
      throw TtsSynthesisException(
        'Windows 系统语音合成失败：${result.stderr.toString().trim()}',
      );
    }
    return file;
  }

  String _selectedSystemVoice(
    String text,
    SpeechSynthesisConfig config,
  ) {
    final voiceMaps = _stringMap(config.options['voiceByLanguage']);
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
    return voiceMaps[language]?.trim() ?? '';
  }

  Future<File?> _waitForValidWav(File file) async {
    final deadline = DateTime.now().add(const Duration(seconds: 3));
    int? lastLength;
    DateTime? stableSince;
    while (DateTime.now().isBefore(deadline)) {
      if (await file.exists()) {
        final length = await file.length();
        if (length > 44) {
          if (length == lastLength) {
            final stable = stableSince;
            if (stable != null &&
                DateTime.now().difference(stable) >=
                    const Duration(milliseconds: 300) &&
                await _isCompleteWav(file, length)) {
              return file;
            }
          } else {
            lastLength = length;
            stableSince = DateTime.now();
          }
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return null;
  }

  Future<bool> _isCompleteWav(File file, int length) async {
    if (length <= 44) return false;
    try {
      final handle = await file.open();
      final bytes = await handle.read(96);
      await handle.close();
      if (bytes.length < 44) return false;
      final data = ByteData.sublistView(Uint8List.fromList(bytes));
      if (String.fromCharCodes(bytes.sublist(0, 4)) != 'RIFF' ||
          String.fromCharCodes(bytes.sublist(8, 12)) != 'WAVE') {
        return true;
      }
      var offset = 12;
      while (offset + 8 <= bytes.length) {
        final id = String.fromCharCodes(bytes.sublist(offset, offset + 4));
        final size = data.getUint32(offset + 4, Endian.little);
        if (id == 'data') {
          return length >= offset + 8 + size;
        }
        offset += 8 + size + (size.isOdd ? 1 : 0);
      }
      return true;
    } catch (_) {
      return false;
    }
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
      } else if (Platform.isAndroid || Platform.isIOS) {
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

Future<String?> _linuxTtsExecutable() async {
  for (final name in <String>['espeak-ng', 'espeak']) {
    try {
      final result = await Process.run(
        'which',
        <String>[name],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(const Duration(seconds: 3));
      if (result.exitCode == 0 && result.stdout.toString().trim().isNotEmpty) {
        return result.stdout.toString().trim();
      }
    } catch (_) {
      // 尝试下一个可执行文件。
    }
  }
  return null;
}

Future<List<SystemTtsVoiceOption>> _linuxSystemTtsVoices() async {
  final exe = await _linuxTtsExecutable();
  if (exe == null) return const <SystemTtsVoiceOption>[];
  try {
    final result = await Process.run(
      exe,
      <String>['--voices'],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    ).timeout(const Duration(seconds: 5));
    if (result.exitCode != 0) return const <SystemTtsVoiceOption>[];
    final lines = result.stdout.toString().split('\n');
    final voices = <SystemTtsVoiceOption>[];
    for (final line in lines.skip(1)) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length < 3) continue;
      final language = parts[1].trim();
      if (language.isEmpty) continue;
      voices.add(SystemTtsVoiceOption(name: language, locale: language));
    }
    voices.sort((a, b) => a.name.compareTo(b.name));
    return voices;
  } catch (_) {
    return const <SystemTtsVoiceOption>[];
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

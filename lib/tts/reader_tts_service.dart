import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/tts/core/reader_speech_session.dart';
import 'package:masiro/tts/playback/reader_audio_bootstrap.dart';
import 'package:masiro/tts/playback/reader_audio_handler.dart';
import 'package:masiro/tts/providers/edge_speech.dart';
import 'package:masiro/tts/providers/tts_synthesizers.dart';
import 'package:masiro/tts/tts_content.dart';
import 'package:masiro/tts/tts_log.dart';
import 'package:masiro/tts/tts_platform.dart';
import 'package:masiro/tts/tts_settings_store.dart';

class ReaderTtsException implements Exception {
  const ReaderTtsException(this.message);
  final String message;
  @override
  String toString() => message;
}

class _ResolvedReaderTts {
  const _ResolvedReaderTts({
    required this.config,
    required this.synthesizer,
  });

  final SpeechSynthesisConfig config;
  final SpeechAudioSynthesizer synthesizer;
}

/// 全局听书服务：顶栏按钮、媒体通知和阅读页都通过它启停，避免同时出现
/// 两套 TTS 播放会话。实例保存在主 isolate 中，退出阅读页不会自动停止。
class ReaderTtsService extends ChangeNotifier {
  ReaderTtsService._();

  static final ReaderTtsService instance = ReaderTtsService._();
  static const _store = TtsSettingsStore();

  ReaderSpeechSession? _session;
  bool _starting = false;
  String? _error;
  String? _lastSessionStatus;

  bool get isSupported => isTtsSupported;
  bool get isStarting => _starting;
  String? get error => _error;

  bool get isActive =>
      _starting || (_session != null && !_session!.isStopped);

  Future<void> startChapter({
    required ChapterDetail chapterDetail,
    required ReadPosition position,
    required int userId,
    required String bookTitle,
    String? coverUrl,
  }) async {
    if (!isSupported) {
      throw const ReaderTtsException('当前平台暂不支持听书');
    }
    if (_session != null) {
      await stop();
    }
    final segments = ttsSegmentsForChapter(chapterDetail);
    if (segments.isEmpty) {
      throw const ReaderTtsException('当前章节没有可朗读内容');
    }
    final settings = await _store.load();
    TtsLog.i(
      'start chapter=${chapterDetail.chapterId} user=$userId '
      'source=${settings.source} segments=${segments.length}',
    );
    final resolved = _resolve(settings);
    final startIndex = ttsStartIndexForPosition(segments, position);
    TtsLog.i(
      'resolved source=${resolved.config.source} '
      'rate=${resolved.config.rate} startIndex=$startIndex '
      'titleLength=${chapterDetail.title.length}',
    );
    TtsLog.i('audio service init begin');
    final handler = await ensureReaderAudioHandler();
    TtsLog.i('audio service init ok handler=${handler.runtimeType}');
    final session = ReaderSpeechSession(
      handler: handler,
      synthesizer: resolved.synthesizer,
    )..addListener(_onSessionChanged);
    _session = session;
    _starting = true;
    _error = null;
    notifyListeners();
    handler.bindSpeechSessionControls(
      ownerKey: this,
      callbacks: TtsMediaCallbacks(
        onPlay: session.onHandlerPlay,
        onPause: session.onHandlerPaused,
        onStop: session.onHandlerStopped,
        onPrevious: session.onHandlerPrevious,
        onNext: session.onHandlerNext,
        onError: session.reportPlaybackError,
      ),
    );
    TtsLog.i('session start begin');
    try {
      await session.start(
        segments,
        accountId: 'tts-user-$userId',
        config: resolved.config,
        startAt: startIndex,
        title: chapterDetail.title,
        artist: bookTitle,
        artUri: (coverUrl ?? '').trim().isEmpty
            ? null
            : Uri.tryParse(coverUrl!.trim()),
      );
      TtsLog.i(
        'session start returned status=${_sessionStatus(session)} '
        'position=${session.position}/${session.segmentCount} '
        'error=${session.error ?? ''}',
      );
      if (session.error != null) {
        throw ReaderTtsException(session.error!);
      }
    } catch (error, stackTrace) {
      TtsLog.e('start failed', error: error, stackTrace: stackTrace);
      _error = error.toString();
      await _releaseSession(session);
      rethrow;
    } finally {
      if (identical(_session, session)) {
        _starting = false;
        notifyListeners();
      }
    }
  }

  Future<void> stop() async {
    TtsLog.i('stop requested');
    final session = _session;
    if (session == null) {
      try {
        await activeReaderAudioHandler?.stop();
      } catch (_) {}
      if (_error != null) {
        _error = null;
        notifyListeners();
      }
      return;
    }
    _session = null;
    _starting = false;
    _lastSessionStatus = null;
    notifyListeners();
    await _releaseSession(session);
    if (_error != null) {
      _error = null;
      notifyListeners();
    }
  }

  Future<void> _releaseSession(ReaderSpeechSession session) async {
    TtsLog.i('release session');
    session.removeListener(_onSessionChanged);
    try {
      await session.stop();
    } catch (_) {}
    session.dispose();
    TtsLog.i('session disposed');
    try {
      activeReaderAudioHandler?.unbindSpeechSessionControls(this);
    } catch (_) {}
  }

  void _onSessionChanged() {
    final session = _session;
    if (session == null) return;
    final status = _sessionStatus(session);
    if (status != _lastSessionStatus) {
      _lastSessionStatus = status;
      TtsLog.i(
        'session state=$status position=${session.position}/'
        '${session.segmentCount} error=${session.error ?? ''}',
      );
    }
    if (session.error != null && session.error != _error) {
      TtsLog.e('session reported error: ${session.error}');
      _error = session.error;
    }
    notifyListeners();
  }

  String _sessionStatus(ReaderSpeechSession session) {
    if (session.isStopped) {
      return session.isCompleted ? 'completed' : 'stopped';
    }
    if (session.isPaused) return 'paused';
    if (session.isLoading) return 'loading';
    return 'playing';
  }

  _ResolvedReaderTts _resolve(TtsSettings settings) {
    switch (settings.source) {
      case 'system':
        return _ResolvedReaderTts(
          config: SpeechSynthesisConfig(
            source: 'system',
            voice: '',
            language: 'zh-CN',
            rate: settings.rate,
            fileExtension: 'wav',
            options: <String, Object?>{
              'engine': settings.systemEngine,
              'voiceByLanguage': Map<String, String>.unmodifiable(
                settings.systemVoiceByLanguage,
              ),
              'localeByLanguage': Map<String, String>.unmodifiable(
                settings.systemLocaleByLanguage,
              ),
            },
          ),
          synthesizer: SystemTtsSynthesizer(),
        );
      case 'custom':
        final custom = settings.custom;
        if (!custom.isConfigured) {
          throw const ReaderTtsException('请先配置自定义 TTS 的服务地址、音色和语言');
        }
        return _ResolvedReaderTts(
          config: SpeechSynthesisConfig(
            source: 'custom',
            voice: custom.voiceId.trim(),
            language: custom.locale.trim(),
            rate: settings.rate,
            fileExtension: 'mp3',
          ),
          synthesizer: CustomTtsSynthesizer(config: custom),
        );
      default:
        return _ResolvedReaderTts(
          config: SpeechSynthesisConfig(
            source: 'edge',
            voice: defaultEdgeVoice.id,
            language: defaultEdgeVoice.locale,
            rate: settings.rate,
            fileExtension: 'mp3',
            options: <String, Object?>{
              'voiceByLanguage': Map<String, String>.unmodifiable(
                settings.edgeVoiceByLanguage,
              ),
            },
          ),
          synthesizer: EdgeTtsSynthesizer(),
        );
    }
  }
}

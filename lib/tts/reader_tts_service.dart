import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:masiro/data/repository/history_repository.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/chapter.dart';
import 'package:masiro/misc/desktop_notification_service.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/render.dart';
import 'package:masiro/tts/core/reader_speech_session.dart';
import 'package:masiro/tts/core/reader_tts_core.dart';
import 'package:masiro/tts/playback/reader_audio_bootstrap.dart';
import 'package:masiro/tts/playback/reader_audio_handler.dart';
import 'package:masiro/tts/providers/edge_speech.dart';
import 'package:masiro/tts/providers/tts_synthesizers.dart';
import 'package:masiro/tts/tts_bookmark.dart';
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
  static const MethodChannel _ohosTtsChannel =
      MethodChannel('com.qingnovel.masiro/tts');

  Future<void> _setOhosTtsActive(bool active) async {
    if (!isOhos) return;
    try {
      await _ohosTtsChannel.invokeMethod<void>(
        'setTtsActive',
        <String, Object>{'active': active},
      );
    } catch (_) {
      // 平台通道不可用时不影响播放；仅用于释放长时任务。
    }
  }

  ReaderSpeechSession? _session;
  Future<bool>? _resumeInFlight;
  ChapterDetail? _cachedChapterDetail;
  int? _cachedChapterNovelId;
  int? _cachedChapterId;
  int? _cachedChapterUserId;
  DateTime? _cachedChapterAt;
  bool _starting = false;
  String? _error;
  String? _lastSessionStatus;
  int? _activeNovelId;
  int? _activeChapterId;
  double _rate = 1.0;
  List<TtsSegment> _segments = const [];
  List<TtsPageBoundary> _pageBoundaries = const [];
  bool _alignToPageStart = false;
  ChapterDetail? _activeChapterDetail;
  int? _userId;
  String? _bookTitle;
  String? _coverUrl;
  bool _firstLineIndent = false;
  bool _advancingChapter = false;
  int _jumpToken = 0;
  int? _currentTtsPageIndex;
  bool _jumping = false;
  ReadPosition? _pendingJumpPosition;
  bool _playAfterLeavingReader = false;
  int? _resumeNovelId;
  int? _resumeChapterId;
  ReadPosition? _resumePosition;
  Timer? _bookmarkTimer;
  Timer? _windowsNotificationTimer;
  String? _lastPlaybackKey;

  bool get isSupported => isTtsSupported;
  bool get isStarting => _starting;
  String? get error => _error;
  double get rate => _rate;
  TtsSegment? get currentSegment => _session?.currentSegment;
  bool get isPaused => _session?.isPaused ?? false;
  bool get isPlaying => _session?.isPlaying ?? false;
  int? get activeNovelId => _activeNovelId;
  int? get activeChapterId => _activeChapterId;
  String? get activeBookTitle => _bookTitle;
  String? get activeChapterTitle => _activeChapterDetail?.title;
  String? get activeCoverUrl => _coverUrl;
  int? get currentTtsPageIndex => _currentTtsPageIndex;
  bool get isJumping => _jumping;
  bool get playAfterLeavingReader => _playAfterLeavingReader;

  void setPlayAfterLeavingReader(bool value) {
    _playAfterLeavingReader = value;
    notifyListeners();
  }

  void updateCurrentTtsPage(int? pageIndex) {
    _currentTtsPageIndex = pageIndex;
  }

  void updateCurrentTtsPosition(ReadPosition position, {int? pageIndex}) {
    _resumeNovelId = _activeNovelId;
    _resumeChapterId = _activeChapterId;
    _resumePosition = position;
    if (pageIndex != null) _currentTtsPageIndex = pageIndex;
    _scheduleBookmarkSave();
  }

  void _scheduleBookmarkSave() {
    _bookmarkTimer?.cancel();
    _bookmarkTimer = Timer(
      const Duration(milliseconds: 800),
      () => unawaited(_persistBookmark()),
    );
  }

  Future<void> _persistBookmark() async {
    final novelId = _activeNovelId;
    final chapterId = _activeChapterId;
    final userId = _userId;
    final position = _resumePosition;
    final chapter = _activeChapterDetail;
    if (novelId == null ||
        chapterId == null ||
        userId == null ||
        position == null ||
        chapter == null) {
      return;
    }
    final session = _session;
    await TtsBookmarkStore.instance.save(
      TtsBookmark(
        novelId: novelId,
        chapterId: chapterId,
        userId: userId,
        novelTitle: _bookTitle ?? '',
        chapterTitle: chapter.title,
        coverUrl: _coverUrl ?? '',
        position: position,
        pageIndex: _currentTtsPageIndex ?? 0,
        segmentIndex: session?.position ?? 0,
        updatedAt: DateTime.now(),
      ),
    );
    final page = _alignToPageStart
        ? (_currentTtsPageIndex != null ? _currentTtsPageIndex! + 1 : 0)
        : 0;
    final playbackKey = '$novelId:$chapterId:$page';
    // 同一页的逐句通知不重复写历史；停止或切页时再更新。
    if (playbackKey != _lastPlaybackKey || !isActive) {
      _lastPlaybackKey = playbackKey;
      var pageCount = 0;
      if (_alignToPageStart) {
        for (final boundary in _pageBoundaries) {
          if (boundary.pageIndex + 1 > pageCount) {
            pageCount = boundary.pageIndex + 1;
          }
        }
      }
      final segmentCount = session?.segmentCount ?? 0;
      final progress = segmentCount > 0
          ? (session?.position ?? 0) / segmentCount
          : 0.0;
      await HistoryRepository().recordPlayback(
        userId: userId,
        novelId: novelId,
        chapterId: chapterId,
        chapterTitle: chapter.title,
        horizontal: _alignToPageStart,
        page: page,
        pageCount: pageCount,
        progress: progress,
        novelTitle: _bookTitle,
        coverUrl: _coverUrl,
      );
    }
  }
  Duration get playbackPosition =>
      activeReaderAudioHandler?.currentPosition ?? Duration.zero;
  Duration? get playbackDuration =>
      activeReaderAudioHandler?.currentDuration;

  bool get isActive =>
      _starting || (_session != null && !_session!.isStopped);
  bool get isRecoverable =>
      _activeChapterDetail != null && _error != null;

  bool isCurrentChapter({required int novelId, required int chapterId}) =>
      _activeNovelId == novelId && _activeChapterId == chapterId;

  Future<void> startChapter({
    required ChapterDetail chapterDetail,
    required ReadPosition position,
    required int userId,
    required String bookTitle,
    required int novelId,
    ChapterContent? content,
    List<TtsPageBoundary> pageBoundaries = const [],
    bool firstLineIndent = false,
    bool alignToPageStart = false,
    bool respectPreviousBookmark = true,
    String? coverUrl,
  }) async {
    if (!isSupported) {
      throw const ReaderTtsException('当前平台暂不支持听书');
    }
    if (_session != null) {
      await stop();
    }
    final segments = content == null
        ? ttsSegmentsForChapter(
            chapterDetail,
            pageBoundaries: pageBoundaries,
          )
        : ttsSegmentsForContent(
            content,
            pageBoundaries: pageBoundaries,
          );
    if (segments.isEmpty) {
      throw const ReaderTtsException('当前章节没有可朗读内容');
    }
    final settings = await _store.load();
    _playAfterLeavingReader = settings.playAfterLeavingReader;
    TtsLog.i(
      'start chapter=${chapterDetail.chapterId} user=$userId '
      'source=${settings.source} segments=${segments.length}',
    );
    final resolved = _resolve(settings);
    _rate = settings.rate;
    _activeNovelId = novelId;
    _activeChapterId = chapterDetail.chapterId;
    _activeChapterDetail = chapterDetail;
    _cachedChapterDetail = chapterDetail;
    _cachedChapterNovelId = novelId;
    _cachedChapterId = chapterDetail.chapterId;
    _cachedChapterUserId = userId;
    _cachedChapterAt = DateTime.now();
    _userId = userId;
    _bookTitle = bookTitle;
    _coverUrl = coverUrl;
    _firstLineIndent = firstLineIndent;
    _segments = segments;
    _pageBoundaries = pageBoundaries;
    _alignToPageStart = alignToPageStart;
    _currentTtsPageIndex = null;
    _lastPlaybackKey = null;
    final previousBookmark = respectPreviousBookmark &&
            _resumeNovelId == novelId &&
            _resumeChapterId == chapterDetail.chapterId
        ? _resumePosition
        : null;
    final atChapterStart = position.elementIndex == 0 &&
        (position.elementCharacterIndex ?? 0) == 0;
    final effectivePosition =
        previousBookmark != null && atChapterStart ? previousBookmark : position;
    _resumeNovelId = novelId;
    _resumeChapterId = chapterDetail.chapterId;
    _resumePosition = effectivePosition;
    final startIndex = alignToPageStart
        ? ttsStartIndexForPageStart(segments, effectivePosition)
        : ttsStartIndexForPosition(segments, effectivePosition);
    TtsLog.i(
      'resolved source=${resolved.config.source} '
      'pageAligned=$alignToPageStart '
      'rate=${resolved.config.rate} startIndex=$startIndex '
      'titleLength=${chapterDetail.title.length}',
    );
    await _setOhosTtsActive(true);
    TtsLog.i('audio service init begin');
    final handler = await ensureReaderAudioHandler();
    TtsLog.i('audio service init ok handler=${handler.runtimeType}');
    await handler.setPlaybackRate(settings.rate);
    TtsLog.i('playback rate applied=${settings.rate}');
    final session = ReaderSpeechSession(
      handler: handler,
      synthesizer: resolved.synthesizer,
      prefetchCount: 4,
    )
      ..addListener(_onSessionChanged)
      ..onChapterCompleted = _onChapterCompleted
      ..canAutoAdvanceChapter = () => _activeChapterDetail != null;
    _session = session;
    _starting = true;
    _error = null;
    _scheduleWindowsNotification();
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
      await _setOhosTtsActive(false);
      rethrow;
    } finally {
      if (identical(_session, session)) {
        _starting = false;
        notifyListeners();
      }
    }
  }

  /// 桌面卡片、快捷控制在没有阅读页时直接从断点启动 TTS。
  /// 不能再绕 reader 路由：无可见窗口时路由不会构建，按钮就等于失效。
  Future<bool> resumeFromBookmark() {
    final existing = _resumeInFlight;
    if (existing != null) return existing;
    final future = _resumeFromBookmark();
    _resumeInFlight = future;
    return future.whenComplete(() {
      if (identical(_resumeInFlight, future)) {
        _resumeInFlight = null;
      }
    });
  }

  Future<bool> _resumeFromBookmark() async {
    if (!isSupported) return false;
    final bookmark = await TtsBookmarkStore.instance.load();
    if (bookmark == null) {
      TtsLog.i('resume-from-bookmark: no bookmark');
      return false;
    }
    if (isActive) {
      if (isPaused) await resume();
      return true;
    }
    try {
      final cachedAt = _cachedChapterAt;
      final cached = _cachedChapterDetail;
      final useCache = cached != null &&
          cachedAt != null &&
          DateTime.now().difference(cachedAt) < const Duration(minutes: 10) &&
          _cachedChapterNovelId == bookmark.novelId &&
          _cachedChapterId == bookmark.chapterId &&
          _cachedChapterUserId == bookmark.userId;
      final ChapterDetail detail;
      if (useCache) {
        detail = cached!;
      } else {
        detail = await getIt<MasiroRepository>().getChapterDetail(
          bookmark.novelId,
          bookmark.chapterId,
        );
      }
      if (detail.levelLimited || detail.paymentInfo != null) {
        TtsLog.i(
          'resume-from-bookmark: chapter not available id=${bookmark.chapterId}',
        );
        return false;
      }
      await startChapter(
        chapterDetail: detail,
        position: bookmark.position,
        userId: bookmark.userId,
        bookTitle: bookmark.novelTitle,
        novelId: bookmark.novelId,
        coverUrl: bookmark.coverUrl,
        respectPreviousBookmark: false,
      );
      _currentTtsPageIndex = bookmark.pageIndex;
      TtsLog.i(
        'resume-from-bookmark: started novel=${bookmark.novelId} '
        'chapter=${bookmark.chapterId} page=${bookmark.pageIndex}',
      );
      return true;
    } catch (error, stackTrace) {
      TtsLog.e('resume-from-bookmark failed', error: error, stackTrace: stackTrace);
      return false;
    }
  }

  void _scheduleWindowsNotification() {
    if (!Platform.isWindows) return;
    _windowsNotificationTimer?.cancel();
    _windowsNotificationTimer = Timer(
      const Duration(milliseconds: 250),
      () => unawaited(_syncWindowsNotification()),
    );
  }

  Future<void> refreshDesktopNotification({bool force = true}) =>
      _syncWindowsNotification(force: force);

  Future<void> _syncWindowsNotification({bool force = false}) async {
    if (!Platform.isWindows) return;
    final notification = DesktopNotificationService.instance;
    if (!isActive) {
      await notification.hideTts();
      return;
    }
    await notification.showTts(
      title: _bookTitle ?? '',
      chapter: _activeChapterDetail?.title ?? '',
      rate: _rate,
      playing: isPlaying,
      force: force,
    );
  }

  Future<void> stop() async {
    TtsLog.i('stop requested');
    await _persistBookmark();
    ++_jumpToken;
    _jumping = false;
    final session = _session;
    if (session == null) {
      try {
        await activeReaderAudioHandler?.stop();
      } catch (_) {}
      await _setOhosTtsActive(false);
      if (_error != null) {
        _error = null;
        notifyListeners();
      }
      return;
    }
    _session = null;
    _starting = false;
    _lastSessionStatus = null;
    _activeNovelId = null;
    _activeChapterId = null;
    _activeChapterDetail = null;
    _userId = null;
    _bookTitle = null;
    _coverUrl = null;
    _firstLineIndent = false;
    _segments = const [];
    _currentTtsPageIndex = null;
    _scheduleWindowsNotification();
    notifyListeners();
    await _releaseSession(session);
    await _setOhosTtsActive(false);
    if (_error != null) {
      _error = null;
      notifyListeners();
    }
  }

  Future<bool> _onChapterCompleted() async {
    if (_advancingChapter) return false;
    final detail = _activeChapterDetail;
    final novelId = _activeNovelId;
    final userId = _userId;
    final bookTitle = _bookTitle;
    if (detail == null || novelId == null || userId == null || bookTitle == null) {
      return false;
    }
    final next = getNextChapter(detail.volumes, detail.chapterId);
    if (next == null) {
      TtsLog.i('chapter end: no next chapter');
      return false;
    }
    _advancingChapter = true;
    try {
      final nextDetail =
          await getIt<MasiroRepository>().getChapterDetail(novelId, next.id);
      if (nextDetail.levelLimited || nextDetail.paymentInfo != null) {
        TtsLog.i('chapter end: next chapter unavailable id=${next.id}');
        return false;
      }
      final content = applyFirstLineIndent(
        nextDetail.content,
        _firstLineIndent,
      );
      TtsLog.i('chapter advance id=${detail.chapterId} -> ${nextDetail.chapterId}');
      await startChapter(
        chapterDetail: nextDetail,
        position: startPosition,
        userId: userId,
        bookTitle: bookTitle,
        novelId: novelId,
        content: content,
        firstLineIndent: _firstLineIndent,
        coverUrl: _coverUrl,
      );
      return true;
    } catch (error, stackTrace) {
      TtsLog.e('chapter advance failed', error: error, stackTrace: stackTrace);
      return false;
    } finally {
      _advancingChapter = false;
    }
  }

  Future<void> jumpToPosition(ReadPosition position) async {
    final session = _session;
    if (session == null || _segments.isEmpty) return;
    if (_jumping) {
      _pendingJumpPosition = position;
      return;
    }
    if (session.isStopped) {
      final detail = _activeChapterDetail;
      final novelId = _activeNovelId;
      final userId = _userId;
      if (detail == null || novelId == null || userId == null) return;
      try {
        await startChapter(
          chapterDetail: detail,
          position: position,
          userId: userId,
          bookTitle: _bookTitle ?? detail.title,
          novelId: novelId,
          content: applyFirstLineIndent(detail.content, _firstLineIndent),
          pageBoundaries: _pageBoundaries,
          firstLineIndent: _firstLineIndent,
          alignToPageStart: _alignToPageStart,
          coverUrl: _coverUrl,
        );
      } catch (error, stackTrace) {
        TtsLog.e('jump restart failed', error: error, stackTrace: stackTrace);
      }
      return;
    }
    final index = ttsStartIndexForPosition(_segments, position);
    final wasPaused = session.isPaused;
    if (session.position == index && session.isPlaying) {
      TtsLog.i('jump already at segment=$index');
      return;
    }
    final token = ++_jumpToken;
    _jumping = true;
    TtsLog.i('jump to segment=$index paused=$wasPaused');
    try {
      // 恢复早期版本的行为：直接 seek。seek 一开始就会把位置和高亮
      // 切到用户点击的句子，再在后台合成目标音频，不能先停在旧句上
      // 等 prepareSegment 完成。
      await session.seek(index);
      // 原本暂停时 seek 不会加载目标句，这里补一次恢复。
      if (!session.isStopped && session.isPaused) {
        await session.resume();
      }
    } catch (error, stackTrace) {
      TtsLog.e('jump failed', error: error, stackTrace: stackTrace);
      if (!wasPaused && !session.isStopped) {
        await session.resume();
      }
    } finally {
      if (token == _jumpToken) {
        _jumping = false;
        notifyListeners();
        final pending = _pendingJumpPosition;
        _pendingJumpPosition = null;
        if (pending != null) {
          unawaited(jumpToPosition(pending));
        }
      }
    }
  }

  Future<void> pause() async {
    final session = _session;
    if (session == null || session.isStopped || session.isPaused) return;
    TtsLog.i('pause requested');
    await session.pause();
    await _persistBookmark();
    notifyListeners();
  }

  Future<void> resume() async {
    final session = _session;
    if (session == null || session.isStopped || !session.isPaused) return;
    TtsLog.i('resume requested');
    await session.resume();
    notifyListeners();
  }

  Future<void> setRate(double value) async {
    final rate = value.clamp(0.5, 3.0).toDouble();
    _rate = rate;
    final settings = await _store.load();
    await _store.save(settings.copyWith(rate: rate));
    await activeReaderAudioHandler?.setPlaybackRate(rate);
    TtsLog.i('rate changed=$rate');
    _scheduleWindowsNotification();
    notifyListeners();
  }

  /// 切换引擎/音色时按新配置重启当前章节，恢复当前句。
  Future<void> restartForSettingsChange({bool resumeAfter = true}) async {
    if (!isActive) return;
    final detail = _activeChapterDetail;
    final novelId = _activeNovelId;
    final userId = _userId;
    if (detail == null || novelId == null || userId == null) return;
    final position = _resumePosition ?? startPosition;
    await startChapter(
      chapterDetail: detail,
      position: position,
      userId: userId,
      bookTitle: _bookTitle ?? detail.title,
      novelId: novelId,
      content: applyFirstLineIndent(detail.content, _firstLineIndent),
      pageBoundaries: _pageBoundaries,
      firstLineIndent: _firstLineIndent,
      alignToPageStart: _alignToPageStart,
      coverUrl: _coverUrl,
    );
    if (!resumeAfter) {
      await pause();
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
    final segment = session.currentSegment;
    if (segment != null && _activeChapterId != null) {
      _resumeNovelId = _activeNovelId;
      _resumeChapterId = _activeChapterId;
      _resumePosition = ReadPosition(
        elementIndex: segment.blockIndex,
        elementTopOffset: 0,
        elementCharacterIndex: segment.startOffset,
        articleCharacterIndex: segment.startOffset,
      );
      if (segment.pageIndex != null) _currentTtsPageIndex = segment.pageIndex;
      _scheduleBookmarkSave();
    }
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
    _scheduleWindowsNotification();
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
    if (settings.source == 'system' && !isTtsSystemSupported) {
      settings = settings.copyWith(source: 'online');
    }
    switch (settings.source) {
      case 'system':
        return _ResolvedReaderTts(
          config: SpeechSynthesisConfig(
            source: 'system',
            voice: '',
            language: 'zh-CN',
            rate: 1.0,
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
            rate: 1.0,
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
            rate: 1.0,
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

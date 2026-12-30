import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:masiro/misc/deep_link_handler.dart';
import 'package:masiro/tts/reader_tts_service.dart';
import 'package:masiro/tts/tts_bookmark.dart';
import 'package:masiro/tts/tts_log.dart';

/// 把 TTS 状态同步给 Android 桌面卡片，并接收卡片按钮发回的命令。
class TtsWidgetService {
  TtsWidgetService._();

  static final TtsWidgetService instance = TtsWidgetService._();
  static const MethodChannel _updateChannel =
      MethodChannel('com.qingnovel.masiro/tts_widget');
  static const MethodChannel _actionChannel =
      MethodChannel('com.qingnovel.masiro/tts_actions');

  Timer? _timer;
  bool _started = false;
  bool _updating = false;
  bool _dirty = false;

  void start() {
    if (_started || !Platform.isAndroid) return;
    _started = true;
    ReaderTtsService.instance.addListener(_schedule);
    _actionChannel.setMethodCallHandler((call) async {
      if (call.method == 'command') {
        await _handleCommand(call.arguments as String? ?? '');
      }
      return null;
    });
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 350), () => unawaited(_run()));
  }

  Future<void> _run() async {
    if (_updating) {
      _dirty = true;
      return;
    }
    _updating = true;
    do {
      _dirty = false;
      try {
        await _push();
      } catch (error) {
        TtsLog.i('tts-widget update failed: $error');
      }
    } while (_dirty);
    _updating = false;
  }

  Future<void> _push() async {
    final service = ReaderTtsService.instance;
    final bookmark = await TtsBookmarkStore.instance.load();
    final active = service.isActive;
    final title = (active ? service.activeBookTitle : null) ??
        bookmark?.novelTitle ??
        '';
    final chapter = (active ? service.activeChapterTitle : null) ??
        bookmark?.chapterTitle ??
        '';
    final coverUrl = (active ? service.activeCoverUrl : null)?.trim().isNotEmpty == true
        ? service.activeCoverUrl!.trim()
        : (bookmark?.coverUrl ?? '');
    String coverPath = '';
    if (coverUrl.isNotEmpty) {
      try {
        coverPath = (await DefaultCacheManager().getSingleFile(coverUrl)).path;
      } catch (_) {
        coverPath = '';
      }
    }
    final novelId = active ? service.activeNovelId : bookmark?.novelId;
    final chapterId = active ? service.activeChapterId : bookmark?.chapterId;
    final route = novelId != null && chapterId != null
        ? 'masiro://reader?novel_id=$novelId&chapter_id=$chapterId'
        : 'masiro://tts/resume';
    await _updateChannel.invokeMethod<void>('update', jsonEncode(<String, Object?>{
      'active': active,
      'playing': service.isPlaying,
      'paused': service.isPaused,
      'rate': service.rate,
      'title': title,
      'chapter': chapter,
      'coverPath': coverPath,
      'hasBookmark': bookmark != null,
      'route': route,
    }));
  }

  Future<void> _handleCommand(String command) async {
    final service = ReaderTtsService.instance;
    switch (command) {
      case 'pause':
        await service.pause();
      case 'stop':
        await service.stop();
      case 'toggle':
        if (!service.isActive) {
          await handleMasiroDeepLink('masiro://tts/resume');
        } else if (service.isPaused) {
          await service.resume();
        } else {
          await service.pause();
        }
      case 'resume':
      case 'play':
        if (service.isActive) {
          if (service.isPaused) await service.resume();
        } else {
          await handleMasiroDeepLink('masiro://tts/resume');
        }
      case 'speedUp':
        if (service.isActive) {
          await service.setRate((service.rate + 0.2).clamp(0.5, 3.0).toDouble());
        }
      case 'speedDown':
        if (service.isActive) {
          await service.setRate((service.rate - 0.2).clamp(0.5, 3.0).toDouble());
        }
    }
    _schedule();
  }
}

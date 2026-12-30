import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/tts/reader_tts_service.dart';
import 'package:masiro/tts/tts_platform.dart';
import 'package:masiro/tts/tts_settings_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Linux 桌面端的最小 TTS 冒烟：
/// Edge 合成文件 -> just_audio_media_kit 播放 -> 读到播放位置 -> 停止。
/// 需要运行在 Xvfb、DBus session 和 PulseAudio null sink 环境中。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Linux TTS 合成并播放', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    JustAudioMediaKit.ensureInitialized(windows: false, linux: true);
    expect(isTtsSupported, isTrue);
    expect(isTtsSystemSupported, isTrue);

    const text = '你好，这是 Linux 语音合成和音频播放测试。';
    final detail = ChapterDetail(
      chapterId: 1,
      title: 'Linux TTS smoke',
      content: ChapterContent(
        elements: <ChapterContentElement>[TextContent(text: text)],
      ),
      textContent: text,
      csrfToken: '',
      volumes: const [],
      paymentInfo: null,
    );

    final service = ReaderTtsService.instance;
    await tester.runAsync(() async {
      await service.startChapter(
        chapterDetail: detail,
        position: startPosition,
        userId: 1,
        bookTitle: 'Linux TTS smoke',
        novelId: 1,
      );
    });
    expect(service.isActive, isTrue);

    await tester.runAsync(() async {
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (DateTime.now().isBefore(deadline) &&
          service.playbackPosition == Duration.zero) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    });
    expect(service.playbackPosition, greaterThan(Duration.zero));

    await tester.runAsync(service.stop);
    expect(service.isActive, isFalse);

    // Linux 系统引擎走 espeak-ng，不应再被隐藏。
    final store = TtsSettingsStore();
    await tester.runAsync(
      () => store.save(
        const TtsSettings(
          source: 'system',
          systemVoiceByLanguage: <String, String>{'chinese': 'cmn'},
        ),
      ),
    );
    await tester.runAsync(() async {
      await service.startChapter(
        chapterDetail: detail,
        position: startPosition,
        userId: 1,
        bookTitle: 'Linux TTS smoke',
        novelId: 1,
      );
    });
    expect(service.isActive, isTrue);
    await tester.runAsync(() async {
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (DateTime.now().isBefore(deadline) &&
          service.playbackPosition == Duration.zero) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    });
    expect(service.playbackPosition, greaterThan(Duration.zero));
    await tester.runAsync(service.stop);
    expect(service.isActive, isFalse);
  });
}

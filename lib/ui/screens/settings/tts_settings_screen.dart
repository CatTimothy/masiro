// ignore_for_file: require_trailing_commas, deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/tts/providers/edge_speech.dart';
import 'package:masiro/tts/providers/tts_synthesizers.dart';
import 'package:masiro/tts/reader_tts_service.dart';
import 'package:masiro/tts/tts_custom_config.dart';
import 'package:masiro/tts/tts_platform.dart';
import 'package:masiro/tts/tts_settings_store.dart';
import 'package:masiro/tts/tts_widget_service.dart';

const _ttsSwitchLoadingTag = 'masiro-tts-switch-loading';

class TtsSettingsScreen extends StatefulWidget {
  const TtsSettingsScreen({super.key});

  @override
  State<TtsSettingsScreen> createState() => _TtsSettingsScreenState();
}

class _TtsSettingsScreenState extends State<TtsSettingsScreen> {
  static const _store = TtsSettingsStore();
  static const _languages = <String>['chinese', 'japanese', 'korean', 'other'];
  static const _languageLabels = <String, String>{
    'chinese': '中文',
    'japanese': '日文',
    'korean': '韩文',
    'other': '英文 / 其他',
  };

  TtsSettings? _settings;
  List<SystemTtsVoiceOption> _systemVoices = const [];
  List<SystemTtsEngineOption> _systemEngines = const [];
  bool _loadingSystem = true;
  Timer? _saveTimer;
  bool _dirty = false;
  int _switchSerial = 0;

  final _endpointController = TextEditingController();
  final _customVoiceController = TextEditingController();
  final _customLocaleController = TextEditingController();
  final _customDisplayNameController = TextEditingController();
  final _customCredentialController = TextEditingController();
  final _customFormatController = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    var settings = await _store.load();
    if (!isTtsSystemSupported && settings.source == 'system') {
      settings = settings.copyWith(source: 'online');
      unawaited(_store.save(settings));
    }
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _fillCustomControllers(settings.custom);
    });
    if (!isTtsSystemSupported) {
      if (mounted) {
        setState(() => _loadingSystem = false);
      }
      return;
    }
    final results = await Future.wait<Object>([
      SystemTtsBridge.voices(),
      SystemTtsBridge.engines(),
    ]);
    if (!mounted) return;
    setState(() {
      _systemVoices = results[0] as List<SystemTtsVoiceOption>;
      _systemEngines = results[1] as List<SystemTtsEngineOption>;
      _loadingSystem = false;
    });
  }

  void _fillCustomControllers(TtsCustomConfig custom) {
    _endpointController.text = custom.endpoint;
    _customVoiceController.text = custom.voiceId;
    _customLocaleController.text = custom.locale;
    _customDisplayNameController.text = custom.displayName;
    _customCredentialController.text = custom.credential;
    _customFormatController.text = custom.audioFormat;
  }

  void _scheduleSave() {
    _dirty = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 350), _saveNow);
  }

  void _saveNow() {
    final settings = _settings;
    if (settings == null) return;
    _dirty = false;
    unawaited(_store.save(settings));
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    if (_dirty) {
      final settings = _settings;
      if (settings != null) unawaited(_store.save(settings));
    }
    _endpointController.dispose();
    _customVoiceController.dispose();
    _customLocaleController.dispose();
    _customDisplayNameController.dispose();
    _customCredentialController.dispose();
    _customFormatController.dispose();
    super.dispose();
  }

  void _update(TtsSettings next) {
    final previous = _settings;
    final previousRate = previous?.rate;
    final previousContinue = previous?.playAfterLeavingReader;
    final previousWidgetStyle = previous?.ttsWidgetStyle;
    setState(() => _settings = next);
    _scheduleSave();
    if (previousContinue != next.playAfterLeavingReader) {
      ReaderTtsService.instance
          .setPlayAfterLeavingReader(next.playAfterLeavingReader);
    }
    if (previousRate != null &&
        (next.rate - previousRate).abs() > 0.0001 &&
        ReaderTtsService.instance.isActive) {
      unawaited(ReaderTtsService.instance.setRate(next.rate));
    }
    if (previousWidgetStyle != next.ttsWidgetStyle) {
      TtsWidgetService.instance.refresh();
    }
    if (previous != null &&
        _synthesisChanged(previous, next) &&
        ReaderTtsService.instance.isActive) {
      unawaited(_restartTtsForSynthesisChange(next));
    }
  }

  bool _synthesisChanged(TtsSettings previous, TtsSettings next) {
    return previous.source != next.source ||
        previous.systemEngine != next.systemEngine ||
        previous.systemVoiceByLanguage.toString() !=
            next.systemVoiceByLanguage.toString() ||
        previous.systemLocaleByLanguage.toString() !=
            next.systemLocaleByLanguage.toString() ||
        previous.edgeVoiceByLanguage.toString() !=
            next.edgeVoiceByLanguage.toString() ||
        previous.custom.encode() != next.custom.encode();
  }

  Future<void> _restartTtsForSynthesisChange(TtsSettings next) async {
    final serial = ++_switchSerial;
    final wasPaused = ReaderTtsService.instance.isPaused;
    _saveTimer?.cancel();
    _dirty = false;
    await ReaderTtsService.instance.pause();
    await _store.save(next);
    if (!mounted) return;
    await SmartDialog.dismiss(tag: _ttsSwitchLoadingTag);
    if (serial != _switchSerial) return;
    unawaited(
      SmartDialog.show<void>(
        tag: _ttsSwitchLoadingTag,
        alignment: Alignment.bottomCenter,
        animationType: SmartAnimationType.fade,
        animationTime: const Duration(milliseconds: 160),
        maskColor: Colors.transparent,
        usePenetrate: true,
        clickMaskDismiss: false,
        keepSingle: true,
        backDismiss: false,
        builder: (_) => const _TtsSwitchLoadingPill(),
      ),
    );
    try {
      await ReaderTtsService.instance.restartForSettingsChange(
        resumeAfter: !wasPaused,
      );
    } catch (error) {
      if (mounted) error.toString().toast();
    } finally {
      if (serial == _switchSerial) {
        await SmartDialog.dismiss(tag: _ttsSwitchLoadingTag);
      }
    }
  }

  void _updateCustom(TtsCustomConfig next) {
    final settings = _settings;
    if (settings == null) return;
    _update(settings.copyWith(custom: next));
  }

  List<EdgeVoice> _edgeVoices(String language) => builtInEdgeVoices
      .where((voice) => voice.language == language)
      .toList(growable: false);

  List<SystemTtsVoiceOption> _voicesForLanguage(String language) {
    return _systemVoices.where((voice) {
      final locale = voice.locale.toLowerCase();
      if (language == 'chinese') return locale.startsWith('zh');
      if (language == 'japanese') return locale.startsWith('ja');
      if (language == 'korean') return locale.startsWith('ko');
      return !locale.startsWith('zh') &&
          !locale.startsWith('ja') &&
          !locale.startsWith('ko');
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('听书与 TTS'),
      ),
      body: settings == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                _sourceCard(settings),
                const SizedBox(height: 12),
                _rateCard(settings),
                const SizedBox(height: 12),
                _readerExitCard(settings),
                const SizedBox(height: 12),
                _cardStyleCard(settings),
                const SizedBox(height: 12),
                if (settings.source == 'online')
                  _onlineCard(settings)
                else if (settings.source == 'system')
                  _systemCard(settings)
                else
                  _customCard(settings),
              ],
            ),
    );
  }

  Widget _sourceCard(TtsSettings settings) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('语音来源', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              showSelectedIcon: false,
              expandedInsets: EdgeInsets.zero,
              segments: [
                const ButtonSegment(
                  value: 'online',
                  label: Text(
                    '在线自然音',
                    maxLines: 1,
                    softWrap: false,
                  ),
                ),
                if (isTtsSystemSupported)
                  const ButtonSegment(
                    value: 'system',
                    label: Text('系统引擎', maxLines: 1, softWrap: false),
                  ),
                const ButtonSegment(
                  value: 'custom',
                  label: Text('自定义', maxLines: 1, softWrap: false),
                ),
              ],
              selected: {settings.source},
              onSelectionChanged: (selection) {
                if (selection.isEmpty) return;
                _update(settings.copyWith(source: selection.first));
              },
            ),
            const SizedBox(height: 10),
            Text(
              switch (settings.source) {
                'system' => '使用本机系统 TTS，正文不发送到在线语音服务；需要设备安装对应语音包。',
                'custom' => '使用你填写的 SSML 语音服务。服务地址、音色、密钥等信息会随 WebDAV 和完整备份同步。',
                _ => '免密钥在线自然音，中日韩自动切换音色。正文会发送到在线语音服务；没有网络时会失败。',
              },
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _readerExitCard(TtsSettings settings) {
    return Card(
      child: SwitchListTile(
        title: const Text('退出阅读页后继续播放'),
        subtitle: Text(
          settings.playAfterLeavingReader
              ? '退出阅读页后继续听书，悬浮条隐藏，可用系统媒体通知控制。'
              : '退出阅读页时停止听书。',
        ),
        value: settings.playAfterLeavingReader,
        onChanged: (value) => _update(
          settings.copyWith(playAfterLeavingReader: value),
        ),
      ),
    );
  }

  Widget _cardStyleCard(TtsSettings settings) {
    final effective = settings.ttsWidgetStyle.isNotEmpty
        ? settings.ttsWidgetStyle
        : (isOhos ? 'mask' : 'gradient');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('桌面听书卡片样式', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              showSelectedIcon: false,
              expandedInsets: EdgeInsets.zero,
              segments: const [
                ButtonSegment(
                  value: 'mask',
                  label: Text('黑色遮罩'),
                ),
                ButtonSegment(
                  value: 'gradient',
                  label: Text('渐变遮罩'),
                ),
              ],
              selected: {effective},
              onSelectionChanged: (selection) {
                if (selection.isEmpty) return;
                _update(settings.copyWith(ttsWidgetStyle: selection.first));
              },
            ),
            const SizedBox(height: 8),
            Text(
              '黑色遮罩只盖住底部控制区；渐变遮罩从透明渐变到黑色。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _rateCard(TtsSettings settings) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '朗读语速',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text('${settings.rate.toStringAsFixed(2)}×'),
              ],
            ),
            Slider(
              value: settings.rate.clamp(0.5, 3.0).toDouble(),
              min: 0.5,
              max: 3.0,
              divisions: 50,
              label: '${settings.rate.toStringAsFixed(2)}×',
              onChanged: (value) =>
                  _update(settings.copyWith(rate: value)),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final value in const [0.8, 1.0, 1.2, 1.5, 2.0])
                  ChoiceChip(
                    label: Text('${value.toStringAsFixed(1)}×'),
                    selected: (settings.rate - value).abs() < 0.005,
                    onSelected: (_) =>
                        _update(settings.copyWith(rate: value)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _onlineCard(TtsSettings settings) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('在线音色', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            const Text('每行对应正文语言；默认会按语言自动选择。'),
            const SizedBox(height: 12),
            for (final language in _languages) ...[
              _edgeVoiceField(settings, language),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }

  Widget _edgeVoiceField(TtsSettings settings, String language) {
    final voices = _edgeVoices(language);
    final current = settings.edgeVoiceByLanguage[language];
    final value = voices.any((voice) => voice.id == current)
        ? current!
        : (voices.isEmpty ? '' : voices.first.id);
    return DropdownButtonFormField<String>(
      value: value.isEmpty ? null : value,
      decoration: InputDecoration(
        labelText: _languageLabels[language],
        border: const OutlineInputBorder(),
      ),
      items: [
        for (final voice in voices)
          DropdownMenuItem(
            value: voice.id,
            child: Text(voice.label),
          ),
      ],
      onChanged: (selected) {
        if (selected == null) return;
        final next = Map<String, String>.of(settings.edgeVoiceByLanguage);
        next[language] = selected;
        _update(settings.copyWith(edgeVoiceByLanguage: next));
      },
    );
  }

  Widget _systemCard(TtsSettings settings) {
    final engineValue = _systemEngines.any(
      (engine) => engine.package == settings.systemEngine,
    )
        ? settings.systemEngine
        : '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('系统引擎', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            if (_systemEngines.isNotEmpty)
              DropdownButtonFormField<String>(
                value: engineValue.isEmpty ? null : engineValue,
                decoration: const InputDecoration(
                  labelText: '语音引擎',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('系统默认')),
                  for (final engine in _systemEngines)
                    DropdownMenuItem(
                      value: engine.package,
                      child: Text(engine.label),
                    ),
                ],
                onChanged: (selected) => _update(
                  settings.copyWith(systemEngine: selected ?? ''),
                ),
              ),
            const SizedBox(height: 8),
            if (_loadingSystem)
              const LinearProgressIndicator()
            else if (_systemVoices.isEmpty)
              const Text('没有读取到系统语音列表，将使用系统默认语音。')
            else
              for (final language in _languages) ...[
                _systemVoiceField(settings, language),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }

  Widget _systemVoiceField(TtsSettings settings, String language) {
    final voices = _voicesForLanguage(language);
    final selectedName = settings.systemVoiceByLanguage[language] ?? '';
    final value = voices.any((voice) => voice.name == selectedName)
        ? selectedName
        : '';
    return DropdownButtonFormField<String>(
      value: value.isEmpty ? null : value,
      decoration: InputDecoration(
        labelText: _languageLabels[language],
        border: const OutlineInputBorder(),
      ),
      items: [
        const DropdownMenuItem(value: '', child: Text('自动')),
        for (final voice in voices)
          DropdownMenuItem(value: voice.name, child: Text(voice.label)),
      ],
      onChanged: (selected) {
        final nextVoices =
            Map<String, String>.of(settings.systemVoiceByLanguage);
        final nextLocales =
            Map<String, String>.of(settings.systemLocaleByLanguage);
        final name = selected ?? '';
        if (name.isEmpty) {
          nextVoices.remove(language);
          nextLocales.remove(language);
        } else {
          nextVoices[language] = name;
          final match = voices.where((voice) => voice.name == name);
          if (match.isNotEmpty) {
            nextLocales[language] = match.first.locale;
          }
        }
        _update(settings.copyWith(
          systemVoiceByLanguage: nextVoices,
          systemLocaleByLanguage: nextLocales,
        ));
      },
    );
  }

  Widget _customCard(TtsSettings settings) {
    final custom = settings.custom;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('自定义 SSML 语音', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text(
              '以下所有字段（包括服务地址、密钥、音色）都会保存在本机设置中，'
              '并进入 WebDAV 同步和完整备份。',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _endpointController,
              decoration: const InputDecoration(
                labelText: '服务地址（HTTPS）',
                hintText: 'https://.../cognitiveservices/v1',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => _updateCustom(custom.copyWith(endpoint: value)),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _customVoiceController,
              decoration: const InputDecoration(
                labelText: '音色 ID',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => _updateCustom(custom.copyWith(voiceId: value)),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _customLocaleController,
              decoration: const InputDecoration(
                labelText: '语言 / Locale',
                hintText: 'zh-CN',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => _updateCustom(custom.copyWith(locale: value)),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _customDisplayNameController,
              decoration: const InputDecoration(
                labelText: '显示名称',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) =>
                  _updateCustom(custom.copyWith(displayName: value)),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<TtsCustomAuthMode>(
              value: custom.authMode,
              decoration: const InputDecoration(
                labelText: '认证方式',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: TtsCustomAuthMode.none,
                  child: Text('无认证'),
                ),
                DropdownMenuItem(
                  value: TtsCustomAuthMode.azureKey,
                  child: Text('Azure 语音密钥（Ocp-Apim-Subscription-Key）'),
                ),
                DropdownMenuItem(
                  value: TtsCustomAuthMode.bearer,
                  child: Text('Bearer Token'),
                ),
              ],
              onChanged: (value) {
                if (value == null) return;
                _updateCustom(custom.copyWith(authMode: value));
              },
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _customCredentialController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: '访问密钥',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) =>
                  _updateCustom(custom.copyWith(credential: value)),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _customFormatController,
              decoration: const InputDecoration(
                labelText: '音频格式',
                hintText: 'audio-24khz-48kbitrate-mono-mp3',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) =>
                  _updateCustom(custom.copyWith(audioFormat: value)),
            ),
            const SizedBox(height: 8),
            Text(
              '当前状态：${custom.isConfigured ? '已配置，可从当前章节开始朗读' : '未配置完成'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _TtsSwitchLoadingPill extends StatelessWidget {
  const _TtsSwitchLoadingPill();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 88),
      child: Material(
        color: Colors.black87,
        elevation: 8,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '正在加载语音…',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.white,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/router.dart';

/// 设置页入口：听书与 TTS。
class TtsSettingsCard extends StatelessWidget {
  const TtsSettingsCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.hardEdge,
      child: ListTile(
        onTap: () => context.push(RoutePath.ttsSettings),
        leading: const Icon(Icons.headphones_rounded),
        title: const Text('听书与 TTS'),
        subtitle: const Text('语音来源、语速、音色与自定义语音'),
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}

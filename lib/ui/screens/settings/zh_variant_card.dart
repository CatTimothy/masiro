import 'package:flutter/material.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/choice_dialog.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/zh_conversion.dart';

/// 简繁转换设置：不转换（默认）/ 一律简体 / 一律繁体。
///
/// 交互与「初始页面」一致：卡片显示当前值，点开单选弹窗。
class ZhVariantCard extends StatefulWidget {
  const ZhVariantCard({super.key});

  @override
  State<ZhVariantCard> createState() => _ZhVariantCardState();
}

class _ZhVariantCardState extends State<ZhVariantCard> {
  String _value = 'none';

  @override
  void initState() {
    super.initState();
    _value = PreferencesRepository().zhVariant;
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Card(
      clipBehavior: Clip.hardEdge,
      child: ListTile(
        leading: const Icon(Icons.translate_rounded),
        title: Text(localizations.zhVariant),
        subtitle: Text(_labelOf(context, _value)),
        onTap: _pick,
      ),
    );
  }

  Future<void> _pick() async {
    final localizations = context.localizations();
    final selected = await showChoiceDialog<String>(
      context: context,
      title: localizations.zhVariant,
      selected: _value,
      options: [
        ('none', localizations.zhVariantNone),
        ('simplified', localizations.zhVariantSimplified),
        ('traditional', localizations.zhVariantTraditional),
      ],
    );
    if (selected == null) {
      return;
    }
    ZhConversion.apply(selected);
    await PreferencesRepository().setZhVariant(selected);
    if (!mounted) {
      return;
    }
    setState(() => _value = selected);
    localizations.zhVariantHint.toast();
  }

  String _labelOf(BuildContext context, String value) {
    final localizations = context.localizations();
    return switch (value) {
      'simplified' => localizations.zhVariantSimplified,
      'traditional' => localizations.zhVariantTraditional,
      _ => localizations.zhVariantNone,
    };
  }
}

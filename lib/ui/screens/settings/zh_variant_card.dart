import 'package:flutter/material.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/zh_conversion.dart';

/// 简繁转换设置：不转换（默认）/ 一律简体 / 一律繁体。
class ZhVariantCard extends StatefulWidget {
  const ZhVariantCard({super.key});

  @override
  State<ZhVariantCard> createState() => _ZhVariantCardState();
}

class _ZhVariantCardState extends State<ZhVariantCard> {
  late String _value;

  @override
  void initState() {
    super.initState();
    _value = PreferencesRepository().zhVariant;
  }

  Future<void> _set(String value) async {
    setState(() => _value = value);
    ZhConversion.apply(value);
    await PreferencesRepository().setZhVariant(value);
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Card(
      clipBehavior: Clip.hardEdge,
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.translate_rounded),
            title: Text(localizations.zhVariant),
            subtitle: Text(localizations.zhVariantHint),
          ),
          RadioListTile<String>(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            value: 'none',
            // ignore: deprecated_member_use
            groupValue: _value,
            title: Text(localizations.zhVariantNone),
            // ignore: deprecated_member_use
            onChanged: (value) => value == null ? null : _set(value),
          ),
          RadioListTile<String>(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            value: 'simplified',
            // ignore: deprecated_member_use
            groupValue: _value,
            title: Text(localizations.zhVariantSimplified),
            // ignore: deprecated_member_use
            onChanged: (value) => value == null ? null : _set(value),
          ),
          RadioListTile<String>(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            value: 'traditional',
            // ignore: deprecated_member_use
            groupValue: _value,
            title: Text(localizations.zhVariantTraditional),
            // ignore: deprecated_member_use
            onChanged: (value) => value == null ? null : _set(value),
          ),
        ],
      ),
    );
  }
}

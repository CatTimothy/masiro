import 'package:flutter/material.dart';
import 'package:masiro/misc/choice_dialog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/bloc/global/app_locale_cubit.dart';
import 'package:masiro/misc/context.dart';

/// 语言选择：跟随系统 / 简体中文 / 繁體中文 / English。
class LanguageCard extends StatelessWidget {
  const LanguageCard({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();

    return BlocBuilder<AppLocaleCubit, AppLanguage>(
      builder: (context, language) {
        return Card(
          clipBehavior: Clip.hardEdge,
          child: ListTile(
            leading: const Icon(Icons.translate_rounded),
            title: Text(localizations.language),
            subtitle: Text(_labelOf(context, language)),
            onTap: () => _pick(context, language),
          ),
        );
      },
    );
  }

  Future<void> _pick(BuildContext context, AppLanguage current) async {
    final cubit = context.read<AppLocaleCubit>();
    final selected = await showChoiceDialog<AppLanguage>(
      context: context,
      title: context.localizations().language,
      selected: current,
      options: [
        for (final language in AppLanguage.values)
          (language, _labelOf(context, language)),
      ],
    );
    if (selected == null) {
      return;
    }
    await cubit.setLanguage(selected);
  }

  String _labelOf(BuildContext context, AppLanguage language) {
    final localizations = context.localizations();
    return switch (language) {
      AppLanguage.system => localizations.languageSystem,
      AppLanguage.simplifiedChinese => localizations.languageZh,
      AppLanguage.traditionalChinese => localizations.languageZhHant,
      AppLanguage.english => localizations.languageEn,
    };
  }
}

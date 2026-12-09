import 'package:flutter/material.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/context.dart';

/// 简介链接处理设置：默认用系统浏览器打开，也可以改成应用内 WebView。
class BriefLinkCard extends StatefulWidget {
  const BriefLinkCard({super.key});

  @override
  State<BriefLinkCard> createState() => _BriefLinkCardState();
}

class _BriefLinkCardState extends State<BriefLinkCard> {
  late bool _inApp;

  @override
  void initState() {
    super.initState();
    _inApp = PreferencesRepository().briefLinkInApp;
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Card(
      margin: EdgeInsets.zero,
      child: SwitchListTile(
        value: _inApp,
        secondary: const Icon(Icons.link_rounded),
        title: Text(localizations.novelBriefLinkInApp),
        subtitle: Text(localizations.novelBriefLinkInAppHint),
        onChanged: (value) async {
          setState(() => _inApp = value);
          await PreferencesRepository().setBriefLinkInApp(value);
        },
      ),
    );
  }
}

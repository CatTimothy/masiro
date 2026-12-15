import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/reader_font.dart';
import 'package:masiro/ui/screens/settings/theme_color_card.dart';
import 'package:masiro/ui/screens/settings/theme_mode_card.dart';

/// 主题设置页：主题模式与主题色集中在这里，设置页只保留入口。
class ThemeScreen extends StatelessWidget {
  const ThemeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(localizations.theme),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: const [
            ThemeModeCard(),
            ThemeColorCard(),
            _UiFontCard(),
          ],
        ),
      ),
    );
  }
}


/// 软件界面字体：系统默认 / 使用阅读自定义字体 / 导入新的界面字体。
class _UiFontCard extends StatefulWidget {
  const _UiFontCard();

  @override
  State<_UiFontCard> createState() => _UiFontCardState();
}

class _UiFontCardState extends State<_UiFontCard> {
  final _prefs = PreferencesRepository();
  String _family = 'system';

  @override
  void initState() {
    super.initState();
    _family = _prefs.uiFontFamily;
  }

  Future<void> _import() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: '字体', extensions: ['ttf', 'otf']),
        ],
      );
      if (file == null) {
        return;
      }
      final path =
          await importUiFontFile(await file.readAsBytes(), file.name);
      if (path == null) {
        return;
      }
      await _prefs.setUiFontFilePath(path);
      await loadCustomUiFont(_prefs);
      if (!mounted) {
        return;
      }
      setState(() => _family = 'custom');
      await _prefs.setUiFontFamily('custom');
      uiFontFamilyNotifier.value = 'custom';
    } catch (_) {
      // 忽略
    }
  }

  Future<void> _remove() async {
    final path = _prefs.uiFontFilePath;
    if (path != null) {
      try {
        await File(path).delete();
      } catch (_) {
        // 已不存在
      }
    }
    await _prefs.setUiFontFilePath(null);
    if (!mounted) {
      return;
    }
    setState(() => _family = 'system');
    await _prefs.setUiFontFamily('system');
    uiFontFamilyNotifier.value = 'system';
  }

  void _select(String value) {
    setState(() => _family = value);
    _prefs.setUiFontFamily(value);
    uiFontFamilyNotifier.value = value;
  }

  @override
  Widget build(BuildContext context) {
    final supports = _prefs.readerFontFilePath != null;
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ListTile(
            leading: Icon(Icons.text_fields_rounded),
            title: Text('界面字体'),
          ),
          for (final entry in const {
            'system': '系统默认',
            'reader': '使用阅读自定义字体',
            'custom': '导入的界面字体',
          }.entries)
            RadioListTile<String>(
              dense: true,
              value: entry.key,
              // ignore: deprecated_member_use
              groupValue: _family,
              title: Text(entry.value),
              subtitle: entry.key == 'reader' && !supports
                  ? const Text('（还没有导入阅读字体）')
                  : null,
              // ignore: deprecated_member_use
              onChanged: (value) {
                if (value != null) {
                  _select(value);
                }
              },
            ),
          ListTile(
            dense: true,
            leading: const Icon(Icons.file_open_outlined),
            title: const Text('导入界面字体文件（.ttf / .otf）'),
            onTap: _import,
          ),
          if (_prefs.uiFontFilePath != null)
            ListTile(
              dense: true,
              leading: const Icon(Icons.delete_outline),
              title: const Text('删除已导入的界面字体'),
              onTap: _remove,
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

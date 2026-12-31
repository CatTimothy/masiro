import 'package:flutter/material.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/desktop_autostart.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/toast.dart';

/// 桌面端开机自启。只影响本机启动项，不参与本地/WebDAV 备份。
class DesktopAutostartCard extends StatefulWidget {
  const DesktopAutostartCard({super.key});

  @override
  State<DesktopAutostartCard> createState() => _DesktopAutostartCardState();
}

class _DesktopAutostartCardState extends State<DesktopAutostartCard> {
  bool _enabled = false;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final enabled = await DesktopAutostart.isEnabled();
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _loading = false;
    });
  }

  Future<void> _toggle(bool value) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await DesktopAutostart.setEnabled(value);
      if (!mounted) return;
      setState(() {
        _enabled = value;
        _saving = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      error.toString().toast();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!isDesktop) return const SizedBox.shrink();
    final localizations = context.localizations();
    return Card(
      clipBehavior: Clip.hardEdge,
      child: SwitchListTile(
        secondary: const Icon(Icons.power_settings_new_rounded),
        title: Text(localizations.desktopAutostart),
        subtitle: Text(localizations.desktopAutostartHint),
        value: _enabled,
        onChanged: _loading || _saving ? null : _toggle,
      ),
    );
  }
}

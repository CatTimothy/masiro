import 'package:flutter/material.dart';
import 'package:masiro/misc/app_links.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/toast.dart';

/// 「其他应用的链接用本应用打开」：显示当前状态，点击进系统设置页（Android）。
class AppLinksCard extends StatefulWidget {
  const AppLinksCard({super.key});

  @override
  State<AppLinksCard> createState() => _AppLinksCardState();
}

class _AppLinksCardState extends State<AppLinksCard>
    with WidgetsBindingObserver {
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 从系统设置页返回后更新状态。
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    final enabled = await appLinksEnabled();
    if (mounted) {
      setState(() => _enabled = enabled);
    }
  }

  Future<void> _openSettings() async {
    final opened = await openAppLinksSettings();
    if (!opened && mounted) {
      context.localizations().appLinksOpenFailed.toast();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.localizations();
    return Card(
      child: ListTile(
        leading: const Icon(Icons.open_in_new_rounded),
        title: Text(l.appLinks),
        subtitle: Text(
          switch (_enabled) {
            true => l.appLinksEnabledHint,
            false => l.appLinksDisabledHint,
            null => l.appLinksUnknownHint,
          },
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: _openSettings,
      ),
    );
  }
}

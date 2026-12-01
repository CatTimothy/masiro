import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/log.dart';
import 'package:masiro/misc/toast.dart';

/// Shows the application logs so users can copy them into a bug report.
class LogsScreen extends StatefulWidget {
  const LogsScreen({super.key});

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> {
  late final LogStore _logStore;

  String _content = '';

  @override
  void initState() {
    super.initState();
    _logStore = getIt<LogStore>();
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final isEmpty = _content.isEmpty;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(localizations.logs),
        actions: [
          IconButton(
            tooltip: localizations.copyLogs,
            onPressed: isEmpty ? null : _copy,
            icon: const Icon(Icons.copy_rounded),
          ),
          IconButton(
            tooltip: localizations.clearLogs,
            onPressed: isEmpty ? null : _clear,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
      body: isEmpty
          ? Center(child: Text(localizations.noLogs))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: SelectableText(
                _content,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ),
    );
  }

  void _refresh() {
    setState(() => _content = _logStore.read());
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _content));
    if (!mounted) {
      return;
    }
    context.localizations().copied.toast();
  }

  Future<void> _clear() async {
    await _logStore.clear();
    if (!mounted) {
      return;
    }
    _refresh();
    context.localizations().logsCleared.toast();
  }
}

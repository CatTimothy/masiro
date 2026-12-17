import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/auth_expired.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';

/// 监听「登录已过期」信号，弹一次底部提示，引导重新登录。
class AuthExpiredWatcher extends StatefulWidget {
  final Widget child;

  const AuthExpiredWatcher({super.key, required this.child});

  @override
  State<AuthExpiredWatcher> createState() => _AuthExpiredWatcherState();
}

class _AuthExpiredWatcherState extends State<AuthExpiredWatcher> {
  var _shown = false;

  @override
  void initState() {
    super.initState();
    authExpired.addListener(_onChanged);
  }

  @override
  void dispose() {
    authExpired.removeListener(_onChanged);
    super.dispose();
  }

  Future<void> _onChanged() async {
    if (!authExpired.value || _shown || !mounted) {
      return;
    }
    _shown = true;
    final localizations = context.localizations();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                localizations.authExpiredTitle,
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(localizations.authExpiredHint),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    clearAuthExpired();
                    context.go(RoutePath.login);
                  },
                  child: Text(localizations.authExpiredRelogin),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    _shown = false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

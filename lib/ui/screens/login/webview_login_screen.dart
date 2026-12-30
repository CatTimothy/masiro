import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/screens/login/login_browser.dart';
import 'package:masiro/ui/screens/login/login_import.dart';
import 'package:masiro/ui/screens/login/webdav_login_button.dart';
import 'package:masiro/ui/widgets/keyboard_control.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

bool _isChinese(BuildContext context) =>
    Localizations.localeOf(context).languageCode.startsWith('zh');

String _localized(
  BuildContext context, {
  required String zh,
  required String en,
}) =>
    _isChinese(context) ? zh : en;

/// 旧版纯 WebView 登录：整页显示站点登录页，用户确认完成登录后点右上角
/// 对勾保存 Cookie。保留原生表单作为默认入口，这个页面作为备用入口。
class WebViewLoginScreen extends StatefulWidget {
  const WebViewLoginScreen({super.key});

  @override
  State<WebViewLoginScreen> createState() => _WebViewLoginScreenState();
}

class _WebViewLoginScreenState extends State<WebViewLoginScreen> {
  LoginBrowser? _browser;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_openBrowser());
  }

  @override
  void dispose() {
    final browser = _browser;
    _browser = null;
    if (browser != null) {
      unawaited(browser.dispose());
    }
    super.dispose();
  }

  Future<void> _openBrowser() async {
    try {
      final browser = await createLoginBrowser();
      if (!mounted) {
        await browser.dispose();
        return;
      }
      setState(() => _browser = browser);
      // 让 WebView 先挂到树上再清 Cookie/加载登录页；鸿蒙 ArkWeb 需要
      // controller 已绑定后再清 Cookie。
      await WidgetsBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await browser.open();
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = _localized(
            context,
            zh: '登录页加载失败，请重试',
            en: 'Could not load the login page. Please try again.',
          );
        });
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _saveCookies() async {
    final browser = _browser;
    if (browser == null || _saving) {
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final cookies = await browser.readCookies();
      if (!mounted) {
        return;
      }
      if (cookies.isEmpty) {
        setState(() {
          _error = _localized(
            context,
            zh: '没有读取到登录 Cookie，请先完成登录',
            en: 'No login cookies were found. Please finish signing in first.',
          );
        });
        return;
      }
      final failure = await context
          .read<UserBloc>()
          .saveCurrentCookieAndUser(cookies);
      if (!mounted) {
        return;
      }
      if (failure != null) {
        setState(() {
          _error = failure.localizedMessage(context.localizations());
        });
        return;
      }
      Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = _localized(
            context,
            zh: '保存登录状态失败，请重试',
            en: 'Could not save your login. Please try again.',
          );
        });
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final browser = _browser;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(RoutePath.home);
            }
          },
          icon: const Icon(Icons.close_rounded),
        ),
        title: Text(localizations.login),
        actions: [
          const WebDavLoginButton(),
          IconButton(
            tooltip: localizations.backupImport,
            icon: const Icon(Icons.settings_backup_restore_rounded),
            onPressed: () => importBackupOnLogin(context),
          ),
          IconButton(
            tooltip: _localized(
              context,
              zh: '保存登录状态',
              en: 'Save login',
            ),
            icon: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: AppLoadingIndicator(strokeWidth: 2.5),
                  )
                : const Icon(Icons.check_rounded),
            onPressed: _saving ? null : _saveCookies,
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (browser != null)
            KeyboardPassthrough(child: browser.buildView(context)),
          if (_loading)
            const ColoredBox(
              color: Colors.white,
              child: Center(child: AppLoadingIndicator()),
            ),
          if (_error != null)
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: Material(
                elevation: 4,
                borderRadius: BorderRadius.circular(12),
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/user/user_bloc.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/debug_tools.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/webview_cookies.dart';
import 'package:masiro/ui/screens/login/login_browser.dart';
import 'package:masiro/ui/screens/login/login_import.dart';
import 'package:masiro/ui/screens/login/webdav_login_button.dart';
import 'package:masiro/ui/screens/login/webview_login_screen.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

bool _isChinese(BuildContext context) =>
    Localizations.localeOf(context).languageCode.startsWith('zh');

String _localized(
  BuildContext context, {
  required String zh,
  required String en,
}) =>
    _isChinese(context) ? zh : en;

class NativeLoginScreen extends StatefulWidget {
  const NativeLoginScreen({super.key});

  @override
  State<NativeLoginScreen> createState() => _NativeLoginScreenState();
}

class _NativeLoginScreenState extends State<NativeLoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _activationCodeController = TextEditingController();

  bool _remember = true;
  bool _obscurePassword = true;
  bool _showActivation = false;
  bool _busy = false;
  bool _challengeVisible = false;
  bool _browserOpened = false;
  bool _submitted = false;
  bool _formPresent = false;
  bool _needReload = false;
  bool _autoSubmit = false;
  bool _loginAttempted = false;
  DateTime? _submittedAt;
  String? _error;
  String? _lastPageUrl;
  String? _lastPageTitle;
  String? _lastPageBody;
  bool? _lastPageHasForm;
  bool? _lastPageChallenge;
  String? _lastError;
  int _attempt = 0;
  LoginBrowser? _browser;

  @override
  void dispose() {
    _attempt++;
    final browser = _browser;
    _browser = null;
    if (browser != null) {
      unawaited(browser.dispose());
    }
    _usernameController.dispose();
    _passwordController.dispose();
    _activationCodeController.dispose();
    super.dispose();
  }

  Future<void> _ensureBrowser() async {
    if (_browser != null) {
      return;
    }
    final browser = await createLoginBrowser();
    if (!mounted) {
      await browser.dispose();
      return;
    }
    setState(() => _browser = browser);
    // 让 WebView 先挂到树上，再清 Cookie/加载登录页。鸿蒙 ArkWeb 的
    // clearAllCookies 需要组件已绑定 controller 后才能稳定生效。
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }

  Future<void> _onLoginPressed() async {
    if (_busy) {
      return;
    }
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() {
        _error = _localized(
          context,
          zh: '请输入账号和密码',
          en: 'Enter your username and password',
        );
      });
      return;
    }

    FocusScope.of(context).unfocus();
    final attempt = ++_attempt;
    setState(() {
      _busy = true;
      _error = null;
      _challengeVisible = false;
      _submitted = false;
    });

    try {
      await _ensureBrowser();
      if (!mounted || attempt != _attempt) {
        return;
      }
      final browser = _browser!;
      if (!_browserOpened) {
        await browser.open();
        _browserOpened = true;
        _formPresent = false;
        _needReload = false;
        _autoSubmit = true;
      } else if (_formPresent && !_needReload) {
        final submitted = await _submitCredentials(browser);
        if (!mounted || attempt != _attempt) {
          return;
        }
        if (!submitted) {
          await _failLogin(
            _localized(
              context,
              zh: '未找到登录表单，请重试',
              en: 'Login form was not found. Please try again.',
            ),
            formPresent: false,
          );
          return;
        }
      } else {
        await browser.reloadLogin();
        _formPresent = false;
        _needReload = false;
        _autoSubmit = true;
      }
      if (!mounted || attempt != _attempt) {
        return;
      }
      unawaited(_poll(attempt));
    } catch (error) {
      _lastError = error.toString();
      if (!mounted || attempt != _attempt) {
        return;
      }
      await _failLogin(
        _localized(
          context,
          zh: '登录环境初始化失败，请重试',
          en: 'Could not initialize the login browser. Please try again.',
        ),
        formPresent: false,
      );
    }
  }

  Future<void> _poll(int attempt) async {
    final startedAt = DateTime.now();
    while (mounted && attempt == _attempt) {
      final browser = _browser;
      if (browser == null) {
        return;
      }
      _LoginPageProbe? probe;
      try {
        probe = await _probe(browser);
      } catch (_) {
        probe = null;
      }
      if (probe != null) {
        // 只要已经提交过，即使 CF 挑战通过后没有回到表单（直接进入后台或
        // 成功页），也继续识别成功/失败，不能依赖 _submitted 仍为 true。
        if (_loginAttempted) {
          final success = probe.body.contains('登录成功') ||
              _isJsonLoginSuccess(probe.body) ||
              _redirectedToAdmin(probe.url);
          final failure = _extractSiteError(probe.body);
          if (success) {
            await _completeLogin(attempt, browser);
            return;
          }
          if (failure != null) {
            await _failLogin(failure, formPresent: probe.form);
            return;
          }
        }

        if (!_submitted) {
          _formPresent = probe.form;
          if (probe.form && !probe.challenge) {
            if (_autoSubmit) {
              final submitted = await _submitCredentials(browser);
              if (!mounted || attempt != _attempt) {
                return;
              }
              if (!submitted) {
                await _failLogin(
                  _localized(
                    context,
                    zh: '未找到登录表单，请重试',
                    en: 'Login form was not found. Please try again.',
                  ),
                  formPresent: false,
                );
                return;
              }
            }
          } else {
            final elapsed = DateTime.now().difference(startedAt);
            if (!_challengeVisible &&
                (probe.challenge || elapsed > const Duration(seconds: 2))) {
              if (mounted) {
                setState(() => _challengeVisible = true);
              }
            }
          }
        } else {
          final submittedAt = _submittedAt;
          final sinceSubmit = submittedAt == null
              ? Duration.zero
              : DateTime.now().difference(submittedAt);
          final interstitial = probe.challenge ||
              (!probe.form && sinceSubmit > const Duration(seconds: 2));
          if (interstitial) {
            // 提交后出现的 CF 中文挑战页 / 空白过渡页 / 二次验证页
            // 之前会被当作“等待结果”而一直隐藏 WebView，导致一直转圈。
            // 这里必须把浏览器亮出来，并允许挑战通过后重新提交表单。
            _submitted = false;
            _autoSubmit = true;
            _formPresent = probe.form;
            if (!_challengeVisible && mounted) {
              setState(() => _challengeVisible = true);
            }
          }
        }
      }

      if (DateTime.now().difference(startedAt) > const Duration(minutes: 2)) {
        if (!mounted || attempt != _attempt) {
          return;
        }
        await _failLogin(
          _localized(
            context,
            zh: '登录超时，请重试',
            en: 'Login timed out. Please try again.',
          ),
          formPresent: false,
        );
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  Future<void> _completeLogin(int attempt, LoginBrowser browser) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted || attempt != _attempt) {
      return;
    }
    List<Cookie> cookies;
    try {
      cookies = await browser.readCookies().timeout(
            const Duration(seconds: 6),
          );
    } catch (_) {
      cookies = const <Cookie>[];
    }
    if (!mounted || attempt != _attempt) {
      return;
    }
    if (cookies.isEmpty) {
      await _failLogin(
        _localized(
          context,
          zh: '登录成功但未读取到登录 Cookie，请重试',
          en: 'Login succeeded but login cookies were not found. Please try again.',
        ),
        formPresent: false,
      );
      return;
    }
    final bloc = context.read<UserBloc>();
    final failure = await bloc.saveCurrentCookieAndUser(cookies);
    if (!mounted || attempt != _attempt) {
      return;
    }
    if (failure != null) {
      await _failLogin(
        failure.localizedMessage(context.localizations()),
        formPresent: false,
      );
      return;
    }
    if (mounted) {
      // 登录真正成功后才提交自动填充上下文，让系统密码保险箱弹出保存提示。
      TextInput.finishAutofillContext();
      context.go(RoutePath.favorites);
    }
  }

  Future<void> _failLogin(
    String message, {
    required bool formPresent,
  }) async {
    if (!mounted) {
      return;
    }
    _lastError = message;
    unawaited(_clearBrowserPassword());
    setState(() {
      _busy = false;
      _submitted = false;
      _autoSubmit = false;
      _challengeVisible = false;
      _formPresent = formPresent;
      // 失败页面可能残留旧错误文本；下次重试先重新加载登录页，避免一提交
      // 就再次读到上一次的错误。
      _needReload = true;
      _loginAttempted = false;
      _submittedAt = null;
      _error = message;
    });
  }

  Future<_LoginPageProbe?> _probe(LoginBrowser browser) async {
    final raw = await browser.evaluate(_probeScript);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      return null;
    }
    final url = '${decoded['url'] ?? ''}';
    final title = '${decoded['title'] ?? ''}';
    final body = '${decoded['body'] ?? ''}';
    final form = decoded['form'] == true;
    final challenge = decoded['challenge'] == true;
    _lastPageUrl = url;
    _lastPageTitle = title;
    _lastPageBody = body.length > 600 ? body.substring(0, 600) : body;
    _lastPageHasForm = form;
    _lastPageChallenge = challenge;
    return _LoginPageProbe(
      form: form,
      challenge: challenge,
      body: body,
      url: url,
    );
  }

  Future<bool> _submitCredentials(LoginBrowser browser) async {
    final script = _buildLoginScript(
      username: _usernameController.text.trim(),
      password: _passwordController.text,
      activationCode: _activationCodeController.text.trim(),
      remember: _remember,
    );
    final raw = await browser.evaluate(script);
    if (raw == null) {
      return false;
    }
    try {
      final result = jsonDecode(raw);
      if (result is! Map || result['ok'] != true) {
        return false;
      }
    } catch (_) {
      return false;
    }
    if (mounted) {
      setState(() {
        _submitted = true;
        _submittedAt = DateTime.now();
        _loginAttempted = true;
        _challengeVisible = false;
        _formPresent = true;
      });
    }
    return true;
  }

  bool _isJsonLoginSuccess(String body) {
    final text = body.trim();
    if (!text.startsWith('{')) {
      return false;
    }
    try {
      final decoded = jsonDecode(text);
      if (decoded is! Map) {
        return false;
      }
      final code = '${decoded['code'] ?? ''}';
      final msg = '${decoded['msg'] ?? ''}';
      final url = '${decoded['url'] ?? ''}';
      return (code == '1' || code == '200') &&
          (msg.contains('登录成功') || url.contains('masiro.me'));
    } catch (_) {
      // 截断的 JSON 仍尝试识别原始转义文本。
      return text.contains('登录成功') ||
          text.contains(r'\u767b\u5f55\u6210\u529f');
    }
  }

  String? _extractSiteError(String body) {
    const messages = <String>[
      '用户名或密码错误',
      '账号不能为空',
      '账号不存在',
      '密码不能为空',
      '验证码错误',
      '登录失败',
    ];
    for (final message in messages) {
      if (body.contains(message)) {
        return message;
      }
    }
    final text = body.trim();
    if (text.startsWith('{')) {
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map && '${decoded['code'] ?? ''}' != '1') {
          final msg = '${decoded['msg'] ?? ''}';
          if (msg.isNotEmpty) {
            return msg;
          }
        }
      } catch (_) {
        // 非 JSON 错误页走普通文本处理。
      }
    }
    return null;
  }

  bool _redirectedToAdmin(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) {
      return false;
    }
    return uri.path.startsWith('/admin') &&
        !uri.path.startsWith('/admin/auth/login');
  }

  Widget _buildForm(BuildContext context) {
    final localizations = context.localizations();
    final scheme = Theme.of(context).colorScheme;
    final activationLabel = _localized(
      context,
      zh: '激活码（可选）',
      en: 'Activation code (optional)',
    );
    final rememberLabel = _localized(
      context,
      zh: '记住登录',
      en: 'Remember me',
    );
    return ColoredBox(
      color: scheme.surface,
      child: SafeArea(
        top: false,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Image.asset('assets/icon/icon.png', width: 72, height: 72),
                  const SizedBox(height: 18),
                  Text(
                    localizations.login,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _usernameController,
                    enabled: !_busy,
                    autofillHints: const [AutofillHints.username],
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: _localized(
                        context,
                        zh: '用户名',
                        en: 'Username',
                      ),
                      prefixIcon: const Icon(Icons.person_outline_rounded),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _passwordController,
                    enabled: !_busy,
                    obscureText: _obscurePassword,
                    autofillHints: const [AutofillHints.password],
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) => _onLoginPressed(),
                    decoration: InputDecoration(
                      labelText: _localized(
                        context,
                        zh: '密码',
                        en: 'Password',
                      ),
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        tooltip: _obscurePassword
                            ? _localized(
                                context,
                                zh: '显示密码',
                                en: 'Show password',
                              )
                            : _localized(
                                context,
                                zh: '隐藏密码',
                                en: 'Hide password',
                              ),
                        onPressed: () {
                          setState(() => _obscurePassword = !_obscurePassword);
                        },
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _busy
                          ? null
                          : () => setState(
                                () => _showActivation = !_showActivation,
                              ),
                      icon: Icon(
                        _showActivation
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                      ),
                      label: Text(activationLabel),
                    ),
                  ),
                  if (_showActivation)
                    TextField(
                      controller: _activationCodeController,
                      enabled: !_busy,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _onLoginPressed(),
                      decoration: InputDecoration(
                        labelText: activationLabel,
                        prefixIcon: const Icon(Icons.vpn_key_outlined),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  CheckboxListTile(
                    value: _remember,
                    onChanged: _busy
                        ? null
                        : (value) {
                            setState(() => _remember = value ?? false);
                          },
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(rememberLabel),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      _error!,
                      style: TextStyle(color: scheme.error),
                    ),
                  ],
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _busy ? null : _onLoginPressed,
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          )
                        : const Icon(Icons.login_rounded),
                    label: Text(localizations.login),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }


  Future<void> _openWebViewLogin() async {
    final browser = _browser;
    _attempt++;
    _browser = null;
    _browserOpened = false;
    if (browser != null) {
      await browser.dispose();
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _error = null;
      _challengeVisible = false;
      _submitted = false;
      _formPresent = false;
      _needReload = false;
      _autoSubmit = false;
      _loginAttempted = false;
      _submittedAt = null;
    });
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const WebViewLoginScreen(),
      ),
    );
    if ((saved ?? false) && mounted) {
      context.go(RoutePath.favorites);
    }
  }

  Future<void> _reloadChallenge() async {
    final browser = _browser;
    if (browser == null) {
      return;
    }
    final attempt = ++_attempt;
    setState(() {
      _busy = true;
      _error = null;
      _challengeVisible = true;
      _submitted = false;
      _autoSubmit = true;
      _formPresent = false;
      _submittedAt = null;
    });
    try {
      // 重新加载登录页，但不清 Cookie：Cloudflare 的验证状态需要跨页面保留。
      await browser.reloadLogin();
    } catch (_) {
      if (!mounted || attempt != _attempt) {
        return;
      }
      await _failLogin(
        _localized(
          context,
          zh: '刷新验证页失败，请重试',
          en: 'Could not reload verification. Please try again.',
        ),
        formPresent: false,
      );
      return;
    }
    if (!mounted || attempt != _attempt) {
      return;
    }
    unawaited(_poll(attempt));
  }

  Future<void> _clearBrowserPassword() async {
    final browser = _browser;
    if (browser == null) {
      return;
    }
    try {
      await browser.evaluate(r"""(() => {
        document.querySelectorAll('input[type="password"]').forEach(
          (el) => { el.value = ''; }
        );
        return 'ok';
      })()""");
    } catch (_) {
      // 清理浏览器内密码失败不影响用户重试。
    }
  }

  Future<void> _exportDebugLog() async {
    final buffer = StringBuffer()
      ..writeln('time: ${DateTime.now().toIso8601String()}')
      ..writeln('os: ${Platform.operatingSystem}')
      ..writeln('browser: ${isDesktop ? 'webview_cef' : 'webview_flutter'}')
      ..writeln('pageUrl: ${_lastPageUrl ?? '-'}')
      ..writeln('pageTitle: ${_lastPageTitle ?? '-'}')
      ..writeln('pageHasForm: ${_lastPageHasForm ?? '-'}')
      ..writeln('pageChallenge: ${_lastPageChallenge ?? '-'}')
      ..writeln('lastError: ${_lastError ?? '-'}')
      ..writeln('busy: $_busy submitted: $_submitted challenge: $_challengeVisible')
      ..writeln('pageBody: ${_lastPageBody ?? '-'}');
    final activeBrowser = _browser;
    try {
      final cookies = activeBrowser == null
          ? null
          : await activeBrowser.readCookies().timeout(
                const Duration(seconds: 2),
              );
      if (cookies != null) {
        final cfNames = cookies
            .where((cookie) => isCloudflareCookieName(cookie.name))
            .map((cookie) => cookie.name)
            .toSet()
            .toList()
          ..sort();
        buffer.writeln(
          'cfCookieNames: ${cfNames.isEmpty ? '-' : cfNames.join(',')}',
        );
      }
    } catch (_) {
      buffer.writeln('cfCookieNames: (read failed)');
    }
    try {
      final support = await getApplicationSupportDirectory().timeout(
        const Duration(seconds: 2),
      );
      final logDir = Directory(p.join(support.path, 'logs'));
      if (logDir.existsSync()) {
        final files = logDir.listSync().whereType<File>().toList()
          ..sort((a, b) => b.path.compareTo(a.path));
        if (files.isNotEmpty) {
          final lines = await files.first.readAsLines().timeout(
            const Duration(seconds: 2),
          );
          buffer
            ..writeln('--- app log (${p.basename(files.first.path)}) ---')
            ..writeln(
              lines.skip(lines.length > 200 ? lines.length - 200 : 0).join('\n'),
            );
        }
      }
    } catch (_) {
      // 读不到应用日志不影响诊断导出。
    }
    final text = buffer.toString();
    if (!mounted) {
      return;
    }
    // 不要先等剪贴板：Windows 上剪贴板被占用时会抛错/卡住，导致后面的
    // 诊断弹窗根本出不来。先展示内容，复制改成弹窗里的显式操作。
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('登录诊断日志'),
        content: SizedBox(
          width: double.maxFinite,
          height: 360,
          child: SingleChildScrollView(
            child: SelectableText(
              text,
              style: const TextStyle(fontSize: 11),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              try {
                await Clipboard.setData(ClipboardData(text: text)).timeout(
                  const Duration(seconds: 2),
                );
              } catch (_) {
                // 复制失败不影响查看诊断内容。
              }
              if (dialogContext.mounted) {
                Navigator.of(dialogContext).pop();
              }
            },
            child: const Text('复制并关闭'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final browser = _browser;
    return AutofillGroup(
      child: Scaffold(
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
          title: Text(
            _challengeVisible
                ? _localized(
                    context,
                    zh: 'Cloudflare 安全验证',
                    en: 'Cloudflare verification',
                  )
                : localizations.login,
          ),
          actions: [
            if (_challengeVisible)
              IconButton(
                tooltip: _localized(
                  context,
                  zh: '刷新验证',
                  en: 'Reload verification',
                ),
                icon: const Icon(Icons.refresh_rounded),
                onPressed: _reloadChallenge,
              ),
            if (showDebugTools)
              IconButton(
                tooltip: '登录诊断日志',
                icon: const Icon(Icons.bug_report_outlined),
                onPressed: _exportDebugLog,
              ),
            IconButton(
              tooltip: _localized(
                context,
                zh: '纯 WebView 登录',
                en: 'WebView login',
              ),
              icon: const Icon(Icons.web_asset),
              onPressed: _openWebViewLogin,
            ),
            const WebDavLoginButton(),
            IconButton(
              tooltip: localizations.backupImport,
              icon: const Icon(Icons.settings_backup_restore_rounded),
              onPressed: () => importBackupOnLogin(context),
            ),
          ],
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (browser != null) browser.buildView(context),
            // CF 验证期间必须让 WebView 独占页面，不能保留隐藏的原生表单。
            if (!_challengeVisible) _buildForm(context),
          ],
        ),
      ),
    );
  }
}

class _LoginPageProbe {
  const _LoginPageProbe({
    required this.form,
    required this.challenge,
    required this.body,
    required this.url,
  });

  final bool form;
  final bool challenge;
  final String body;
  final String url;
}

const _probeScript = r'''
(() => {
  const findLoginForm = () => {
    const byId = document.querySelector('#loginForm');
    if (byId) {
      return byId;
    }
    return Array.from(document.querySelectorAll('form')).find(
      (f) =>
        f.querySelector('[name="username"]') &&
        f.querySelector('[name="password"]')
    ) || null;
  };
  const form = findLoginForm();
  const body = document.body ? (document.body.innerText || '') : '';
  const title = document.title || '';
  const cfIframe = !!document.querySelector(
    'iframe[src*="challenges.cloudflare.com"]'
  );
  const challenge =
    title.includes('Just a moment') ||
    title.includes('Attention Required') ||
    cfIframe ||
    body.includes('Verify you are human') ||
    body.includes('Checking your browser') ||
    body.includes('Enable JavaScript and cookies');
  return JSON.stringify({
    form: !!form,
    challenge: challenge,
    body: body.slice(0, 4000),
    url: location.href,
    title: title,
  });
})()
''';

String _buildLoginScript({
  required String username,
  required String password,
  required String activationCode,
  required bool remember,
}) {
  final u = jsonEncode(username);
  final p = jsonEncode(password);
  final a = jsonEncode(activationCode);
  final r = remember ? 'true' : 'false';
  return '''
(() => {
  const findLoginForm = () => {
    const byId = document.querySelector('#loginForm');
    if (byId) {
      return byId;
    }
    return Array.from(document.querySelectorAll('form')).find(
      (f) =>
        f.querySelector('[name="username"]') &&
        f.querySelector('[name="password"]')
    ) || null;
  };
  const form = findLoginForm();
  if (!form) {
    return JSON.stringify({ok: false, error: 'no-form'});
  }
  const setValue = (name, value) => {
    const el = form.querySelector('[name="' + name + '"]');
    if (!el) {
      return false;
    }
    const proto = Object.getPrototypeOf(el);
    const desc = Object.getOwnPropertyDescriptor(proto, 'value');
    if (desc && desc.set) {
      desc.set.call(el, value);
    } else {
      el.value = value;
    }
    el.dispatchEvent(new Event('input', {bubbles: true}));
    el.dispatchEvent(new Event('change', {bubbles: true}));
    return true;
  };
  if (!setValue('username', $u)) {
    return JSON.stringify({ok: false, error: 'missing-username'});
  }
  if (!setValue('password', $p)) {
    return JSON.stringify({ok: false, error: 'missing-password'});
  }
  setValue('activationcode', $a);
  const rememberInput = form.querySelector('[name="remember"]');
  if (rememberInput) {
    rememberInput.checked = $r;
    rememberInput.dispatchEvent(new Event('change', {bubbles: true}));
  }
  const submitButton = form.querySelector(
    'button[type="submit"], input[type="submit"]'
  );
  if (submitButton) {
    submitButton.click();
  } else if (form.requestSubmit) {
    form.requestSubmit();
  } else {
    form.submit();
  }
  return JSON.stringify({ok: true});
})()
''';
}

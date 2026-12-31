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
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/webview_cookies.dart';
import 'package:masiro/ui/screens/login/login_browser.dart';
import 'package:masiro/ui/screens/login/login_import.dart';
import 'package:masiro/ui/screens/login/webdav_login_button.dart';
import 'package:masiro/ui/screens/login/webview_login_screen.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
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

enum _AuthMode { login, register, forgot }

class NativeLoginScreen extends StatefulWidget {
  const NativeLoginScreen({super.key});

  @override
  State<NativeLoginScreen> createState() => _NativeLoginScreenState();
}

class _NativeLoginScreenState extends State<NativeLoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _activationCodeController = TextEditingController();
  final _registerUsernameController = TextEditingController();
  final _registerNameController = TextEditingController();
  final _registerEmailController = TextEditingController();
  final _registerActivationCodeController = TextEditingController();
  final _registerPasswordController = TextEditingController();
  final _registerConfirmController = TextEditingController();
  final _forgotAccountController = TextEditingController();
  final _forgotCodeController = TextEditingController();
  final _forgotPasswordController = TextEditingController();
  final _forgotConfirmController = TextEditingController();

  final _usernameFocus = FocusNode(debugLabel: 'login-username');
  final _passwordFocus = FocusNode(debugLabel: 'login-password');
  final Map<TextEditingController, TextEditingValue> _lastInputValues = {};
  final List<String> _inputEvents = <String>[];

  _AuthMode _mode = _AuthMode.login;
  bool _sendingCode = false;
  String? _notice;
  String _formToken = '';
  int _registerCodeWait = 0;
  int _forgotCodeWait = 0;
  Timer? _registerCodeTimer;
  Timer? _forgotCodeTimer;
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
  void initState() {
    super.initState();
    _watchLoginInput('username', _usernameController);
    _watchLoginInput('password', _passwordController, secret: true);
    _watchLoginInput('activationCode', _activationCodeController);
    _watchLoginInput('registerUsername', _registerUsernameController);
    _watchLoginInput('registerName', _registerNameController);
    _watchLoginInput('registerEmail', _registerEmailController);
    _watchLoginInput(
      'registerActivationCode',
      _registerActivationCodeController,
    );
    _watchLoginInput(
      'registerPassword',
      _registerPasswordController,
      secret: true,
    );
    _watchLoginInput(
      'registerConfirm',
      _registerConfirmController,
      secret: true,
    );
    _watchLoginInput('forgotAccount', _forgotAccountController);
    _watchLoginInput('forgotCode', _forgotCodeController);
    _watchLoginInput('forgotPassword', _forgotPasswordController, secret: true);
    _watchLoginInput('forgotConfirm', _forgotConfirmController, secret: true);
    _usernameFocus.addListener(() {
      _recordInput('focus field=username hasFocus=${_usernameFocus.hasFocus}');
    });
    _passwordFocus.addListener(() {
      _recordInput('focus field=password hasFocus=${_passwordFocus.hasFocus}');
    });
    HardwareKeyboard.instance.addHandler(_onLoginHardwareKey);
  }

  @override
  void dispose() {
    _attempt++;
    final browser = _browser;
    _browser = null;
    if (browser != null) {
      unawaited(browser.dispose());
    }
    _registerCodeTimer?.cancel();
    _forgotCodeTimer?.cancel();
    _usernameController.dispose();
    _passwordController.dispose();
    _activationCodeController.dispose();
    _registerUsernameController.dispose();
    _registerNameController.dispose();
    _registerEmailController.dispose();
    _registerActivationCodeController.dispose();
    _registerPasswordController.dispose();
    _registerConfirmController.dispose();
    _forgotAccountController.dispose();
    _forgotCodeController.dispose();
    _forgotPasswordController.dispose();
    _forgotConfirmController.dispose();
    HardwareKeyboard.instance.removeHandler(_onLoginHardwareKey);
    _usernameFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  void _recordInput(String message) {
    if (!showDebugTools) {
      return;
    }
    final line = '${DateTime.now().toIso8601String()} $message';
    _inputEvents.add(line);
    if (_inputEvents.length > 400) {
      _inputEvents.removeRange(0, _inputEvents.length - 400);
    }
  }

  String _quotedForLog(String value) {
    final encoded = jsonEncode(value);
    if (encoded.length <= 160) {
      return encoded;
    }
    return '${encoded.substring(0, 157)}...';
  }

  void _watchLoginInput(
    String field,
    TextEditingController controller, {
    bool secret = false,
  }) {
    _lastInputValues[controller] = controller.value;
    controller.addListener(() {
      final previous = _lastInputValues[controller] ?? TextEditingValue.empty;
      final current = controller.value;
      if (previous == current) {
        return;
      }
      _lastInputValues[controller] = current;
      final diff = current.text.length - previous.text.length;
      final selection = current.selection;
      final composing = current.composing;
      final textPart = secret
          ? 'text=<masked>'
          : 'text=${_quotedForLog(current.text)}';
      _recordInput(
        'input field=$field delta=$diff '
        'len=${current.text.length} $textPart '
        'selection=${selection.baseOffset},${selection.extentOffset} '
        'composing=${composing.start},${composing.end}',
      );
    });
  }

  bool _onLoginHardwareKey(KeyEvent event) {
    if (!showDebugTools) {
      return false;
    }
    if (event is! KeyDownEvent &&
        event is! KeyRepeatEvent &&
        event is! KeyUpEvent) {
      return false;
    }
    final type = event is KeyDownEvent
        ? 'down'
        : event is KeyRepeatEvent
            ? 'repeat'
            : 'up';
    final usernameFocused = _usernameFocus.hasFocus;
    if (usernameFocused) {
      final character = event is KeyDownEvent
          ? event.character
          : event is KeyRepeatEvent
              ? event.character
              : null;
      _recordInput(
        'key type=$type logical=${event.logicalKey.keyLabel} '
        'physical=${event.physicalKey.usbHidUsage} '
        'char=${character == null ? '-' : _quotedForLog(character)} '
        'field=username',
      );
    } else {
      // 不在用户名框中时只记录键名，不记录输入字符，避免把密码写进日志。
      _recordInput(
        'key type=$type logical=${event.logicalKey.keyLabel} '
        'field=other(character hidden)',
      );
    }
    return false;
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

  String _modeTitle(BuildContext context) {
    switch (_mode) {
      case _AuthMode.login:
        return context.localizations().login;
      case _AuthMode.register:
        return _localized(context, zh: '注册', en: 'Register');
      case _AuthMode.forgot:
        return _localized(context, zh: '重置密码', en: 'Reset password');
    }
  }

  void _switchMode(
    _AuthMode mode, {
    String? notice,
    String? username,
  }) {
    if (_mode == mode) {
      return;
    }
    _attempt++;
    final previous = _mode;
    final fallbackUsername = previous == _AuthMode.register
        ? _registerUsernameController.text.trim()
        : previous == _AuthMode.forgot
            ? _forgotAccountController.text.trim()
            : '';
    if (mode == _AuthMode.login &&
        _usernameController.text.trim().isEmpty &&
        (username ?? fallbackUsername).isNotEmpty) {
      _usernameController.text = username ?? fallbackUsername;
    }
    setState(() {
      _mode = mode;
      _busy = false;
      _error = null;
      _notice = notice;
      _sendingCode = false;
      _challengeVisible = false;
      _submitted = false;
      _formPresent = false;
      _needReload = _browserOpened;
      _autoSubmit = false;
      _loginAttempted = false;
      _submittedAt = null;
      _formToken = '';
    });
  }

  void _setAuthError(String message) {
    if (!mounted) {
      return;
    }
    setState(() {
      _error = message;
      _notice = null;
      _challengeVisible = false;
    });
  }

  Future<void> _runAuthRequest({
    required bool sendingCode,
    required Future<void> Function(int attempt) body,
  }) async {
    if (_busy) {
      return;
    }
    final attempt = ++_attempt;
    setState(() {
      _busy = true;
      _sendingCode = sendingCode;
      _error = null;
      _notice = null;
      _challengeVisible = false;
      _submitted = false;
      _loginAttempted = false;
      _autoSubmit = false;
      _needReload = false;
      _submittedAt = null;
    });
    try {
      await body(attempt);
    } catch (_) {
      if (mounted && attempt == _attempt) {
        _setAuthError(
          _localized(
            context,
            zh: '网络错误，稍后重试!',
            en: 'Network error. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted && attempt == _attempt) {
        setState(() {
          _busy = false;
          _sendingCode = false;
        });
      }
    }
  }

  Future<bool> _prepareSiteSession(int attempt) async {
    try {
      await _ensureBrowser();
      if (!mounted || attempt != _attempt) {
        return false;
      }
      final browser = _browser;
      if (browser == null) {
        return false;
      }
      if (!_browserOpened) {
        await browser.open();
        if (!mounted || attempt != _attempt) {
          return false;
        }
        _browserOpened = true;
      } else if (!_formPresent || _formToken.isEmpty) {
        // 页面不在登录表单上时才重新加载；保留 Cookie，CF clearance 仍有效。
        await browser.reloadLogin();
        if (!mounted || attempt != _attempt) {
          return false;
        }
      }
      _needReload = false;
      _formPresent = false;
      _formToken = '';
      final startedAt = DateTime.now();
      while (mounted && attempt == _attempt) {
        _LoginPageProbe? probe;
        try {
          probe = await _probe(browser);
        } catch (_) {
          probe = null;
        }
        if (!mounted || attempt != _attempt) {
          return false;
        }
        if (probe != null && probe.form && probe.token.isNotEmpty) {
          _formPresent = true;
          _formToken = probe.token;
          if (_challengeVisible) {
            setState(() => _challengeVisible = false);
          }
          return true;
        }
        final elapsed = DateTime.now().difference(startedAt);
        if (!_challengeVisible &&
            ((probe?.challenge ?? false) ||
                elapsed > const Duration(seconds: 2))) {
          setState(() => _challengeVisible = true);
        }
        if (elapsed > const Duration(minutes: 2)) {
          return false;
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    } catch (_) {
      return false;
    }
    return false;
  }

  String _buildAuthRequestScript(
    String path,
    Map<String, String> fields,
  ) {
    final body = Uri(
      queryParameters: {
        ...fields,
        '_token': _formToken,
      },
    ).query;
    return '''
(() => {
  const token = ${jsonEncode(_formToken)};
  if (!token) {
    return JSON.stringify({error: 'no-token'});
  }
  try {
    const xhr = new XMLHttpRequest();
    xhr.open('POST', ${jsonEncode(path)}, false);
    xhr.setRequestHeader(
      'Content-Type',
      'application/x-www-form-urlencoded; charset=UTF-8'
    );
    xhr.setRequestHeader('X-Requested-With', 'XMLHttpRequest');
    xhr.setRequestHeader('X-CSRF-TOKEN', token);
    xhr.send(${jsonEncode(body)});
    return JSON.stringify({status: xhr.status, text: xhr.responseText});
  } catch (e) {
    return JSON.stringify({error: String(e)});
  }
})()
''';
  }

  Future<Map<String, dynamic>?> _postSiteAuth(
    String path,
    Map<String, String> fields,
  ) async {
    final browser = _browser;
    final token = _formToken;
    if (browser == null || token.isEmpty) {
      return null;
    }
    String? raw;
    try {
      raw = await browser
          .evaluate(_buildAuthRequestScript(path, fields))
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      raw = null;
    }
    if (raw == null || raw.isEmpty) {
      _formPresent = false;
      _formToken = '';
      return null;
    }
    try {
      final transport = jsonDecode(raw);
      if (transport is! Map || transport['status'] != 200) {
        _formPresent = false;
        _formToken = '';
        return null;
      }
      final text = '${transport['text'] ?? ''}';
      final decoded = jsonDecode(text);
      if (decoded is Map) {
        return decoded.cast<String, dynamic>();
      }
    } catch (_) {
      // 非 JSON（例如 CF 二次挑战）按网络错误处理。
    }
    _formPresent = false;
    _formToken = '';
    return null;
  }

  String? _responseMessage(Map<String, dynamic>? data) {
    if (data == null) {
      return null;
    }
    final msg = '${data['msg'] ?? ''}'.trim();
    return msg.isEmpty ? null : msg;
  }

  void _startCodeCooldown({required bool register}) {
    if (register) {
      _registerCodeTimer?.cancel();
      setState(() => _registerCodeWait = 30);
      _registerCodeTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        setState(() {
          if (_registerCodeWait <= 1) {
            _registerCodeWait = 0;
            timer.cancel();
          } else {
            _registerCodeWait--;
          }
        });
      });
    } else {
      _forgotCodeTimer?.cancel();
      setState(() => _forgotCodeWait = 30);
      _forgotCodeTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        setState(() {
          if (_forgotCodeWait <= 1) {
            _forgotCodeWait = 0;
            timer.cancel();
          } else {
            _forgotCodeWait--;
          }
        });
      });
    }
  }

  bool _validEmail(String email) {
    return RegExp(r'^\w+([-+.]\w+)*@\w+([-.]\w+)*\.\w+([-.]\w+)*$')
        .hasMatch(email);
  }

  Future<void> _sendRegisterCode() async {
    final email = _registerEmailController.text.trim();
    if (email.isEmpty) {
      _setAuthError(_localized(context, zh: '请填写邮箱！', en: 'Enter your email.'));
      return;
    }
    if (!_validEmail(email)) {
      _setAuthError(
        _localized(context, zh: '邮箱格式不正确！', en: 'Invalid email address.'),
      );
      return;
    }
    await _runAuthRequest(
      sendingCode: true,
      body: (attempt) async {
        final ready = await _prepareSiteSession(attempt);
        if (!mounted || attempt != _attempt) {
          return;
        }
        if (!ready) {
          _setAuthError(
            _localized(
              context,
              zh: '网络验证超时，请重试',
              en: 'Verification timed out. Please try again.',
            ),
          );
          return;
        }
        final data = await _postSiteAuth('/mail/send', {'email': email});
        if (!mounted || attempt != _attempt) {
          return;
        }
        if ('${data?['code'] ?? ''}' == '1') {
          setState(() {
            _error = null;
            _notice = _localized(
              context,
              zh: '邮件发送成功!',
              en: 'Code sent.',
            );
          });
          _startCodeCooldown(register: true);
        } else {
          _setAuthError(
            _responseMessage(data) ??
                _localized(
                  context,
                  zh: '邮件发送失败!',
                  en: 'Could not send the code.',
                ),
          );
        }
      },
    );
  }

  Future<void> _sendForgotCode() async {
    final username = _forgotAccountController.text.trim();
    if (username.isEmpty) {
      _setAuthError(
        _localized(context, zh: '账号不能为空!', en: 'Enter your account.'),
      );
      return;
    }
    await _runAuthRequest(
      sendingCode: true,
      body: (attempt) async {
        final ready = await _prepareSiteSession(attempt);
        if (!mounted || attempt != _attempt) {
          return;
        }
        if (!ready) {
          _setAuthError(
            _localized(
              context,
              zh: '网络验证超时，请重试',
              en: 'Verification timed out. Please try again.',
            ),
          );
          return;
        }
        final data = await _postSiteAuth('/mail/active', {
          'username': username,
          'title': '重置密码',
        });
        if (!mounted || attempt != _attempt) {
          return;
        }
        if ('${data?['code'] ?? ''}' == '1') {
          setState(() {
            _error = null;
            _notice = _localized(
              context,
              zh: '邮件发送成功!',
              en: 'Code sent.',
            );
          });
          _startCodeCooldown(register: false);
        } else {
          _setAuthError(
            _responseMessage(data) ??
                _localized(
                  context,
                  zh: '邮件发送失败!',
                  en: 'Could not send the code.',
                ),
          );
        }
      },
    );
  }

  Future<void> _register() async {
    final username = _registerUsernameController.text.trim();
    final name = _registerNameController.text.trim();
    final email = _registerEmailController.text.trim();
    final activationCode = _registerActivationCodeController.text.trim();
    final password = _registerPasswordController.text;
    final confirm = _registerConfirmController.text;
    if (username.isEmpty ||
        name.isEmpty ||
        email.isEmpty ||
        activationCode.isEmpty ||
        password.isEmpty ||
        confirm.isEmpty) {
      _setAuthError(
        _localized(context, zh: '请填写完整注册信息', en: 'Fill in all fields.'),
      );
      return;
    }
    if (!_validEmail(email)) {
      _setAuthError(
        _localized(context, zh: '邮箱格式不正确！', en: 'Invalid email address.'),
      );
      return;
    }
    if (password != confirm) {
      _setAuthError(
        _localized(
          context,
          zh: '两次输入的密码不一致',
          en: 'The passwords do not match.',
        ),
      );
      return;
    }
    await _runAuthRequest(
      sendingCode: false,
      body: (attempt) async {
        final ready = await _prepareSiteSession(attempt);
        if (!mounted || attempt != _attempt) {
          return;
        }
        if (!ready) {
          _setAuthError(
            _localized(
              context,
              zh: '网络验证超时，请重试',
              en: 'Verification timed out. Please try again.',
            ),
          );
          return;
        }
        final data = await _postSiteAuth('/register', {
          'username': username,
          'name': name,
          'email': email,
          'activationcode': activationCode,
          'password': password,
          'password_confirm': confirm,
        });
        if (!mounted || attempt != _attempt) {
          return;
        }
        if ('${data?['code'] ?? ''}' == '1') {
          final message = _responseMessage(data) ??
              _localized(context, zh: '注册成功!', en: 'Registered.');
          final url = '${data?['url'] ?? ''}'.trim();
          await _handleAuthSuccess(
            attempt: attempt,
            message: message,
            url: url,
            registration: true,
          );
        } else {
          _setAuthError(
            _responseMessage(data) ??
                _localized(
                  context,
                  zh: '系统错误,注册失败!',
                  en: 'Registration failed.',
                ),
          );
        }
      },
    );
  }

  Future<void> _resetPassword() async {
    final username = _forgotAccountController.text.trim();
    final code = _forgotCodeController.text.trim();
    final password = _forgotPasswordController.text;
    final confirm = _forgotConfirmController.text;
    if (username.isEmpty ||
        code.isEmpty ||
        password.isEmpty ||
        confirm.isEmpty) {
      _setAuthError(
        _localized(
          context,
          zh: '请填写完整重置信息',
          en: 'Fill in all reset fields.',
        ),
      );
      return;
    }
    if (password != confirm) {
      _setAuthError(
        _localized(
          context,
          zh: '两次输入的密码不一致',
          en: 'The passwords do not match.',
        ),
      );
      return;
    }
    await _runAuthRequest(
      sendingCode: false,
      body: (attempt) async {
        final ready = await _prepareSiteSession(attempt);
        if (!mounted || attempt != _attempt) {
          return;
        }
        if (!ready) {
          _setAuthError(
            _localized(
              context,
              zh: '网络验证超时，请重试',
              en: 'Verification timed out. Please try again.',
            ),
          );
          return;
        }
        final data = await _postSiteAuth('/resetPassword', {
          'username': username,
          'activationcode': code,
          'password': password,
          'password_confirm': confirm,
        });
        if (!mounted || attempt != _attempt) {
          return;
        }
        if ('${data?['code'] ?? ''}' == '1') {
          final message = _responseMessage(data) ??
              _localized(context, zh: '密码重置成功!', en: 'Password reset.');
          await _handleAuthSuccess(
            attempt: attempt,
            message: message,
            url: '${data?['url'] ?? ''}'.trim(),
            registration: false,
          );
        } else {
          _setAuthError(
            _responseMessage(data) ??
                _localized(
                  context,
                  zh: '系统错误,密码重置失败!',
                  en: 'Password reset failed.',
                ),
          );
        }
      },
    );
  }

  Future<void> _handleAuthSuccess({
    required int attempt,
    required String message,
    required String url,
    required bool registration,
  }) async {
    if (!mounted || attempt != _attempt) {
      return;
    }
    if (!registration) {
      _switchMode(
        _AuthMode.login,
        notice: message,
        username: _forgotAccountController.text.trim(),
      );
      return;
    }
    final uri = Uri.tryParse(url);
    final isLoginUrl = url.isEmpty ||
        (uri != null && uri.path.contains('/auth/login')) ||
        url.contains('#tologin');
    if (isLoginUrl) {
      _switchMode(
        _AuthMode.login,
        notice: message,
        username: _registerUsernameController.text.trim(),
      );
      return;
    }
    // 网站注册成功后会自动跳转到 data.url。这里按同样逻辑让 WebView 跳转；
    // 如果站点自动登录，就保存 Cookie；否则退回登录页。
    setState(() {
      _error = null;
      _notice = message;
    });
    await Future<void>.delayed(const Duration(seconds: 1));
    final browser = _browser;
    if (!mounted || attempt != _attempt || browser == null) {
      return;
    }
    try {
      await browser.evaluate(
        'window.location.href = ${jsonEncode(url)}',
      );
    } catch (_) {
      _switchMode(
        _AuthMode.login,
        notice: message,
        username: _registerUsernameController.text.trim(),
      );
      return;
    }
    final landed = await _waitForPostAuthLanding(attempt);
    if (!mounted || attempt != _attempt) {
      return;
    }
    if (landed) {
      await _saveCurrentSessionAfterRegister(attempt, message);
    } else {
      _switchMode(
        _AuthMode.login,
        notice: message,
        username: _registerUsernameController.text.trim(),
      );
    }
  }

  Future<bool> _waitForPostAuthLanding(int attempt) async {
    final browser = _browser;
    if (browser == null) {
      return false;
    }
    final startedAt = DateTime.now();
    while (mounted && attempt == _attempt) {
      _LoginPageProbe? probe;
      try {
        probe = await _probe(browser);
      } catch (_) {
        probe = null;
      }
      if (!mounted || attempt != _attempt) {
        return false;
      }
      final elapsed = DateTime.now().difference(startedAt);
      if (probe != null) {
        if (probe.form &&
            probe.url.contains('/auth/login') &&
            elapsed > const Duration(seconds: 5)) {
          return false;
        }
        if (probe.url.startsWith('http') &&
            !probe.url.contains('/auth/login') &&
            !probe.challenge &&
            elapsed > const Duration(seconds: 1)) {
          return true;
        }
      }
      if (!_challengeVisible &&
          ((probe?.challenge ?? false) ||
              elapsed > const Duration(seconds: 2))) {
        setState(() => _challengeVisible = true);
      }
      if (elapsed > const Duration(seconds: 60)) {
        return false;
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    return false;
  }

  Future<void> _saveCurrentSessionAfterRegister(
    int attempt,
    String message,
  ) async {
    final browser = _browser;
    if (browser == null || !mounted) {
      return;
    }
    try {
      final cookies = await browser.readCookies().timeout(
            const Duration(seconds: 6),
          );
      if (!mounted || attempt != _attempt) {
        return;
      }
      if (cookies.isEmpty) {
        throw StateError('no-cookies');
      }
      final failure = await context.read<UserBloc>().saveCurrentCookieAndUser(
            cookies,
          );
      if (!mounted || attempt != _attempt) {
        return;
      }
      if (failure != null) {
        _switchMode(
          _AuthMode.login,
          notice: message,
          username: _registerUsernameController.text.trim(),
        );
        return;
      }
      TextInput.finishAutofillContext();
      context.go(RoutePath.favorites);
    } catch (_) {
      if (mounted) {
        _switchMode(
          _AuthMode.login,
          notice: message,
          username: _registerUsernameController.text.trim(),
        );
      }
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
    final token = '${decoded['token'] ?? ''}';
    _lastPageUrl = url;
    _lastPageTitle = title;
    _lastPageBody = body.length > 600 ? body.substring(0, 600) : body;
    _lastPageHasForm = form;
    _lastPageChallenge = challenge;
    _formToken = token;
    return _LoginPageProbe(
      form: form,
      challenge: challenge,
      body: body,
      url: url,
      token: token,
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

  Widget _authField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool obscureText = false,
    TextInputAction textInputAction = TextInputAction.next,
    ValueChanged<String>? onSubmitted,
    Iterable<String>? autofillHints,
    TextInputType? keyboardType,
    Widget? suffixIcon,
    FocusNode? focusNode,
  }) {
    final isWindows = Platform.isWindows;
    return TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: !_busy,
      obscureText: obscureText,
      keyboardType: keyboardType,
      // Windows 的中文 IME 在同时存在 Autofill/回车动作时容易重复提交
      // 组合文本；登录字段在 Windows 上关闭自动填充和回车动作，统一由
      // 登录按钮提交。
      autofillHints: isWindows ? null : autofillHints,
      textInputAction: isWindows ? TextInputAction.none : textInputAction,
      onSubmitted: isWindows ? null : onSubmitted,
      enableSuggestions: !isWindows,
      autocorrect: !isWindows,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        suffixIcon: suffixIcon,
        border: const OutlineInputBorder(),
      ),
    );
  }

  Widget _codeRow({
    required BuildContext context,
    required TextEditingController controller,
    required String fieldLabel,
    required String buttonLabel,
    required int waitSeconds,
    required VoidCallback onPressed,
  }) {
    final disabled = _busy || waitSeconds > 0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _authField(
            controller: controller,
            label: fieldLabel,
            icon: Icons.vpn_key_outlined,
            textInputAction: TextInputAction.next,
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 56,
          child: OutlinedButton(
            onPressed: disabled ? null : onPressed,
            child: _sendingCode
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: AppLoadingIndicator(strokeWidth: 2.5),
                  )
                : Text(
                    waitSeconds > 0
                        ? _localized(
                            context,
                            zh: '$waitSeconds 秒',
                            en: '$waitSeconds s',
                          )
                        : buttonLabel,
                    style: const TextStyle(fontSize: 13),
                  ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildLoginFields(BuildContext context) {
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
    return [
      _authField(
        controller: _usernameController,
        label: _localized(context, zh: '用户名', en: 'Username'),
        icon: Icons.person_outline_rounded,
        autofillHints: const [AutofillHints.username],
        focusNode: _usernameFocus,
      ),
      const SizedBox(height: 14),
      _authField(
        controller: _passwordController,
        label: _localized(context, zh: '密码', en: 'Password'),
        icon: Icons.lock_outline_rounded,
        obscureText: _obscurePassword,
        autofillHints: const [AutofillHints.password],
        focusNode: _passwordFocus,
        onSubmitted: (_) {
          _recordInput('submit field=password');
          _onLoginPressed();
        },
        suffixIcon: IconButton(
          tooltip: _obscurePassword
              ? _localized(context, zh: '显示密码', en: 'Show password')
              : _localized(context, zh: '隐藏密码', en: 'Hide password'),
          onPressed: () {
            setState(() => _obscurePassword = !_obscurePassword);
          },
          icon: Icon(
            _obscurePassword
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
          ),
        ),
      ),
      const SizedBox(height: 14),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: _busy
              ? null
              : () => setState(() => _showActivation = !_showActivation),
          icon: AnimatedRotation(
            turns: _showActivation ? 0.5 : 0,
            duration: motionDuration(context, kThemeAnimationDuration),
            child: const Icon(Icons.expand_more_rounded),
          ),
          label: Text(activationLabel),
        ),
      ),
      animatedSize(
        context,
        _showActivation
            ? _authField(
                controller: _activationCodeController,
                label: activationLabel,
                icon: Icons.vpn_key_outlined,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _onLoginPressed(),
              )
            : const SizedBox(width: double.infinity),
      ),
      CheckboxListTile(
        value: _remember,
        onChanged: _busy
            ? null
            : (value) => setState(() => _remember = value ?? false),
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(rememberLabel),
      ),
    ];
  }

  List<Widget> _buildRegisterFields(BuildContext context) {
    return [
      _authField(
        controller: _registerUsernameController,
        label: _localized(context, zh: '用户名', en: 'Username'),
        icon: Icons.person_outline_rounded,
        autofillHints: const [AutofillHints.username],
      ),
      const SizedBox(height: 14),
      _authField(
        controller: _registerNameController,
        label: _localized(context, zh: '昵称', en: 'Nickname'),
        icon: Icons.auto_awesome_outlined,
        autofillHints: const [AutofillHints.name],
      ),
      const SizedBox(height: 14),
      _authField(
        controller: _registerEmailController,
        label: _localized(context, zh: '邮箱', en: 'Email'),
        icon: Icons.mail_outline_rounded,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
      ),
      const SizedBox(height: 14),
      _codeRow(
        context: context,
        controller: _registerActivationCodeController,
        fieldLabel: _localized(context, zh: '激活码', en: 'Activation code'),
        buttonLabel: _localized(context, zh: '获取激活码', en: 'Get code'),
        waitSeconds: _registerCodeWait,
        onPressed: _sendRegisterCode,
      ),
      const SizedBox(height: 14),
      _authField(
        controller: _registerPasswordController,
        label: _localized(context, zh: '密码', en: 'Password'),
        icon: Icons.lock_outline_rounded,
        obscureText: true,
        autofillHints: const [AutofillHints.newPassword],
      ),
      const SizedBox(height: 14),
      _authField(
        controller: _registerConfirmController,
        label: _localized(
          context,
          zh: '请重复输入密码',
          en: 'Repeat password',
        ),
        icon: Icons.lock_outline_rounded,
        obscureText: true,
        autofillHints: const [AutofillHints.newPassword],
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _register(),
      ),
    ];
  }

  List<Widget> _buildForgotFields(BuildContext context) {
    return [
      _authField(
        controller: _forgotAccountController,
        label: _localized(context, zh: '账号', en: 'Account'),
        icon: Icons.person_outline_rounded,
        autofillHints: const [AutofillHints.username],
      ),
      const SizedBox(height: 14),
      _codeRow(
        context: context,
        controller: _forgotCodeController,
        fieldLabel: _localized(context, zh: '验证码', en: 'Code'),
        buttonLabel: _localized(context, zh: '获取验证码', en: 'Get code'),
        waitSeconds: _forgotCodeWait,
        onPressed: _sendForgotCode,
      ),
      const SizedBox(height: 14),
      _authField(
        controller: _forgotPasswordController,
        label: _localized(context, zh: '新密码', en: 'New password'),
        icon: Icons.lock_outline_rounded,
        obscureText: true,
        autofillHints: const [AutofillHints.newPassword],
      ),
      const SizedBox(height: 14),
      _authField(
        controller: _forgotConfirmController,
        label: _localized(
          context,
          zh: '请重复输入密码',
          en: 'Repeat password',
        ),
        icon: Icons.lock_outline_rounded,
        obscureText: true,
        autofillHints: const [AutofillHints.newPassword],
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _resetPassword(),
      ),
    ];
  }

  Widget _buildPrimaryButton(BuildContext context) {
    final localizations = context.localizations();
    final loading = _busy && !_sendingCode;
    Widget iconFor(IconData icon) {
      if (!loading) {
        return Icon(icon);
      }
      return const SizedBox(
        width: 18,
        height: 18,
        child: AppLoadingIndicator(strokeWidth: 2.5),
      );
    }

    switch (_mode) {
      case _AuthMode.login:
        return FilledButton.icon(
          onPressed: _busy ? null : _onLoginPressed,
          icon: iconFor(Icons.login_rounded),
          label: Text(localizations.login),
        );
      case _AuthMode.register:
        return FilledButton.icon(
          onPressed: _busy ? null : _register,
          icon: iconFor(Icons.person_add_alt_1_rounded),
          label: Text(_localized(context, zh: '注册', en: 'Sign up')),
        );
      case _AuthMode.forgot:
        return FilledButton.icon(
          onPressed: _busy ? null : _resetPassword,
          icon: iconFor(Icons.lock_reset_rounded),
          label: Text(
            _localized(context, zh: '重置密码', en: 'Reset password'),
          ),
        );
    }
  }

  Widget _buildBottomLinks(BuildContext context) {
    if (_mode == _AuthMode.login) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TextButton(
            onPressed: _busy ? null : () => _switchMode(_AuthMode.forgot),
            child: Text(_localized(context, zh: '忘记密码 ?', en: 'Forgot password?')),
          ),
          TextButton(
            onPressed: _busy ? null : () => _switchMode(_AuthMode.register),
            child: Text(_localized(context, zh: '去注册', en: 'Sign up')),
          ),
        ],
      );
    }
    return Center(
      child: TextButton(
        onPressed: _busy ? null : () => _switchMode(_AuthMode.login),
        child: Text(_localized(context, zh: '去登录', en: 'Go to login')),
      ),
    );
  }

  Widget _buildForm(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
                    _modeTitle(context),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 24),
                  if (_mode == _AuthMode.login) ..._buildLoginFields(context),
                  if (_mode == _AuthMode.register)
                    ..._buildRegisterFields(context),
                  if (_mode == _AuthMode.forgot) ..._buildForgotFields(context),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(_error!, style: TextStyle(color: scheme.error)),
                  ],
                  if (_notice != null) ...[
                    const SizedBox(height: 10),
                    Text(_notice!, style: TextStyle(color: scheme.primary)),
                  ],
                  const SizedBox(height: 12),
                  _buildPrimaryButton(context),
                  const SizedBox(height: 4),
                  _buildBottomLinks(context),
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
      ..writeln('pageBody: ${_lastPageBody ?? '-'}')
      ..writeln('platform: ${Platform.operatingSystemVersion}')
      ..writeln('locale: ${Platform.localeName}')
      ..writeln('keyboardType: username=text password=text')
      ..writeln('textInputAction: username=next password=done');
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
    buffer
      ..writeln('--- login input events ---')
      ..writeln(_inputEvents.isEmpty ? '-' : _inputEvents.join('\n'));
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

  Widget _autofillScope(Widget child) {
    return Platform.isWindows ? child : AutofillGroup(child: child);
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final browser = _browser;
    return _autofillScope(
      Scaffold(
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
                : _modeTitle(context),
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
    required this.token,
  });

  final bool form;
  final bool challenge;
  final String body;
  final String url;
  final String token;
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
  const tokenInput = document.querySelector('input[name="_token"]');
  const token = tokenInput ? (tokenInput.value || '') : '';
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
    token: token,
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

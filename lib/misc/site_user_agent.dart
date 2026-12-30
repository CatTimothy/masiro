import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/platform.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 非 Android 平台直连请求沿用的 UA。
const desktopFirefoxUserAgent =
    'Mozilla/5.0 (X11; Linux x86_64; rv:129.0) Gecko/20100101 Firefox/129.0';

const _filesChannel = MethodChannel('com.qingnovel.masiro/files');
const _cacheKey = 'site_webview_user_agent';

/// 与登录 WebView 共用的编译期覆盖值。
const _uaOverride = String.fromEnvironment('MASIRO_LOGIN_UA');

String? _webViewUserAgent;

/// 站点直连请求使用的 UA。
///
/// `cf_clearance` 与通过验证时的 UA 绑定，所以 Android 上必须与 WebView
/// 的真实 UA 一致；其它平台保持原来的 Firefox UA。
String get siteUserAgent => _webViewUserAgent ?? desktopFirefoxUserAgent;

/// 需要移动版页面的请求使用的 UA。
String get siteMobileUserAgent => _webViewUserAgent ?? mobileChromeUserAgent;

@visibleForTesting
void debugSetWebViewUserAgent(String? value) => _webViewUserAgent = value;

/// 在创建 Dio 之前调用，确定本次运行使用的 UA。
///
/// 后台 Isolate 没有 Activity 通道，只读主 Isolate 缓存的值。主 Isolate
/// 有缓存时先用缓存、不阻塞启动，稍后再核对；WebView 随系统更新后
/// UA 变化时通过 [onChanged] 通知。
Future<void> initSiteUserAgent({
  required bool background,
  required void Function(String userAgent) onChanged,
}) async {
  if (!isAndroid) {
    return;
  }
  if (_uaOverride.isNotEmpty) {
    _webViewUserAgent = _uaOverride;
    return;
  }
  try {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_cacheKey);
    if (cached != null && cached.isNotEmpty) {
      _webViewUserAgent = cached;
      if (!background) {
        Timer(const Duration(seconds: 3), () async {
          if (await _refresh(prefs)) {
            onChanged(siteUserAgent);
          }
        });
      }
      return;
    }
    if (!background) {
      await _refresh(prefs);
    }
  } catch (error) {
    debugPrint('init site user agent failed: $error');
  }
}

/// 读取 WebView 的真实 UA；有变化时返回 true。
Future<bool> _refresh(SharedPreferences prefs) async {
  try {
    final value = await _filesChannel
        .invokeMethod<String>('webViewUserAgent')
        .timeout(const Duration(seconds: 3));
    if (value == null || value.isEmpty || value == _webViewUserAgent) {
      return false;
    }
    _webViewUserAgent = value;
    await prefs.setString(_cacheKey, value);
    return true;
  } catch (error) {
    // 读不到时保留现有 UA，请求仍可发出。
    debugPrint('read webview user agent failed: $error');
    return false;
  }
}

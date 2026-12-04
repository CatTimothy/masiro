import { FlutterAbility, FlutterEngine, MethodChannel, MethodCall, MethodResult } from '@ohos/flutter_ohos';
import { webview } from '@kit.ArkWeb';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';

/**
 * 鸿蒙侧补充的通道：
 * - com.qingnovel.masiro/cookies：读取 WebView 的 cookie。
 *   webview_cookie_manager / webview_flutter 在鸿蒙上都没有「读 cookie」的接口，
 *   而站点会话 cookie 通常是 HttpOnly，document.cookie 读不到，
 *   所以用 ArkWeb 的 WebCookieManager 原生读取。
 */
export default class EntryAbility extends FlutterAbility {
  configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    GeneratedPluginRegistrant.registerWith(flutterEngine)

    const channel = new MethodChannel(
      flutterEngine.dartExecutor,
      'com.qingnovel.masiro/cookies',
    );
    channel.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult) => {
        if (call.method === 'getCookies') {
          const url = (call.argument('url') as string) ?? '';
          webview.WebCookieManager.fetchCookie(url)
            .then((cookie: string) => {
              result.success(cookie ?? '');
            })
            .catch((error: Error) => {
              result.error('cookie_error', `${error}`, null);
            });
          return;
        }
        result.notImplemented();
      },
    });
  }
}
